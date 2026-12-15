import Foundation

@MainActor private final class SimulatedUpdater: UpdateDriver {
    var automatic = false
    var canCheck = true
    var lastCheck: Date?
    var checks = 0
    var startError: Error?
    func start() throws {
        if let startError { throw startError }
    }
    func check() { checks += 1; canCheck = false }
}

@MainActor func exerciseUpdates() {
    let missing = UpdateConfiguration(info: [:])
    check(missing == .missing)
    check(UpdateConfiguration(info: ["SUFeedURL": ""]) == .missing)
    check(UpdateConfiguration(info: ["SUFeedURL": "invalid", "SUPublicEDKey": "invalid"]) == .invalid)
    for config in [missing, .invalid] {
        let model = Updates()
        model.start(config) { fatalError("No updater should be constructed") }
        model.check()
        model.setAutomatic(true)
        check(!model.enabled && !model.canCheck && !model.automatic && model.lastCheck == nil)
        check(!model.available && !model.message.isEmpty)
    }

    let failed = Updates()
    let broken = SimulatedUpdater()
    broken.startError = CocoaError(.fileReadCorruptFile)
    failed.start(.ready) { broken }
    failed.check()
    check(!failed.enabled && !failed.canCheck && broken.checks == 0)

    let model = Updates()
    let driver = SimulatedUpdater()
    var menuAvailable = false
    model.menuChanged = { [weak model] in menuAvailable = model?.available == true }
    model.start(.ready) { driver }
    model.start(.ready) { fatalError("Already started") }
    check(model.enabled && model.canCheck && driver.checks == 0 && !model.automatic)
    model.setAutomatic(true)
    check(driver.automatic && model.automatic)
    model.check()
    model.check()
    check(driver.checks == 1 && !model.canCheck && model.status == .checking)
    driver.canCheck = true
    let offline = URLError(.notConnectedToInternet)
    model.finished(error: NSError(domain: "wrapper", code: 1, userInfo: [NSUnderlyingErrorKey: offline]))
    check(model.message.contains("offline") && model.canCheck && !menuAvailable && model.lastCheck == nil)
    model.check()
    check(driver.checks == 2)
    driver.lastCheck = Date()
    driver.canCheck = true
    model.finished(noUpdate: true)
    check(model.lastCheck == driver.lastCheck && model.status == .noUpdate && !menuAvailable)
    model.found("Test")
    check(menuAvailable && model.message.contains("Test") && model.canCheck)
    model.check()
    check(driver.checks == 3 && menuAvailable)
    model.dismissReminder()
    check(!menuAvailable)
    driver.canCheck = true
    model.finished(error: URLError(.timedOut))
    check(model.canCheck && model.status != .noUpdate && !model.available)
    model.finished(error: URLError(.cancelled))
    check(model.status == .idle)
    model.setAutomatic(false)
    check(!driver.automatic)
}
