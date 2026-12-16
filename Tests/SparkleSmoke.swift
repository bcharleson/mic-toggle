import Foundation
import Sparkle

// Link against the framework inside the built bundle. This executable does
// not link the mic controller, hotkeys, audio hardware or the application.
@main struct SparkleSmoke {
    @MainActor static func main() throws {
        let contents = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("Contents")
        let infoData = try Data(contentsOf: contents.appendingPathComponent("Info.plist"))
        let info = try PropertyListSerialization.propertyList(from: infoData, format: nil) as! [String: Any]
        let framework = Bundle(for: SPUUpdater.self)
        let comparator = SUStandardVersionComparator.default
        precondition(comparator.compareVersion("3", toVersion: "4") == .orderedAscending)
        precondition(comparator.compareVersion("4", toVersion: "5") == .orderedAscending)
        precondition(comparator.compareVersion("5", toVersion: "5") == .orderedSame)
        precondition(framework.bundleURL.resolvingSymlinksInPath() ==
            contents.appendingPathComponent("Frameworks/Sparkle.framework").resolvingSymlinksInPath())
        precondition(info["SUEnableAutomaticChecks"] as? Bool == false)
        precondition(info["SUAllowsAutomaticUpdates"] as? Bool == false)
        precondition(info["SUVerifyUpdateBeforeExtraction"] as? Bool == true)
        let model = Updates()
        let config = UpdateConfiguration(info: info)
        if config == .missing {
            precondition(info["SUFeedURL"] == nil && info["SUPublicEDKey"] == nil)
            model.start(config) { fatalError("Unconfigured build tried to start Sparkle") }
            model.check()
            model.setAutomatic(true)
            precondition(!model.enabled && !model.canCheck && !model.automatic && !model.available)
        } else {
            precondition(config == .ready, "Invalid release configuration")
        }
        // Optional ObjC callbacks can silently stop matching after an SDK update.
        let driver = SparkleDriver(model)
        for name in ["standardUserDriverShouldHandleShowingScheduledUpdate:andInImmediateFocus:",
                     "standardUserDriverWillHandleShowingUpdate:forUpdate:state:",
                     "standardUserDriverWillFinishUpdateSession",
                     "updater:didFinishUpdateCycleForUpdateCheck:error:"] {
            precondition(driver.responds(to: NSSelectorFromString(name)), name)
        }
        print("Embedded Sparkle loaded. Delegate callbacks verified. Configuration \(config). No online check.")
    }
}
