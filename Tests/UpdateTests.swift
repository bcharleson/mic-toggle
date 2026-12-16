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

// RFC 8032 §7.1, test 2. Only the published public bytes, message and
// signature are used. No private material or generated key is needed.
func exerciseReleaseCheck() {
    let key = "PUAXw+hDiVqStwqnTRt+vJyYLM8uxJaMwM1V8Sr0Zgw="
    let signature = "kqAJqfDUyrhyDoILX2QlQKKye1QWUD+Ps3YiI+vbadoIWsHkPhWZbkWPNhPQ8R2MOHsurrQwKu6wDSkWErsMAA=="
    let feed = "https://bcharleson.github.io/mic-toggle/appcast.xml"
    let filename = "MicToggle-1.1.1-macOS-universal.zip"
    let info: [String: Any] = [
        "CFBundleIdentifier": "local.mictoggle.MicToggle", "CFBundleVersion": "4",
        "CFBundleShortVersionString": "1.1.1", "SUFeedURL": feed, "SUPublicEDKey": key,
        "SUVerifyUpdateBeforeExtraction": true, "SUEnableAutomaticChecks": false, "SUAllowsAutomaticUpdates": false
    ]
    let xml = """
    <rss version="2.0" xmlns:sparkle="\(ReleaseCheck.namespace)"><channel><item>
    <sparkle:version>4</sparkle:version><sparkle:shortVersionString>1.1.1</sparkle:shortVersionString>
    <enclosure url="https://github.com/bcharleson/mic-toggle/releases/download/v1.1.1/\(filename)"
        length="1" sparkle:edSignature="\(signature)"/>
    </item></channel></rss>
    """
    func valid(_ text: String, previous: Int = 3, byte: UInt8 = 0x72, actual: [String: Any]? = nil) -> Bool {
        do {
            try ReleaseCheck.validate(info: actual ?? info, previous: previous, feed: feed, key: key,
                                      filename: filename, archive: Data([byte]), xml: Data(text.utf8))
            return true
        } catch { return false }
    }
    check(valid(xml))
    check(!valid(xml, byte: 0x73))
    check(!valid(xml, previous: 4))
    check(!valid(xml.replacingOccurrences(of: signature, with: "")))
    check(!valid(xml.replacingOccurrences(of: "length=\"1\"", with: "length=\"2\"")))
    check(!valid(xml.replacingOccurrences(of: "v1.1.1/", with: "v1.1.0/")))
    check(!valid(xml.replacingOccurrences(of: ">4<", with: ">3<")))
    check(!valid(xml.replacingOccurrences(of: ">1.1.1<", with: ">1.1.2<")))
    for field in ["SUFeedURL", "SUPublicEDKey", "CFBundleIdentifier", "SUVerifyUpdateBeforeExtraction"] {
        var incomplete = info
        incomplete.removeValue(forKey: field)
        check(!valid(xml, actual: incomplete))
    }
    for badFeed in [feed.replacingOccurrences(of: "https:", with: "http:"), feed + "#fragment", "invalid"] {
        check(UpdateConfiguration(info: ["SUFeedURL": badFeed, "SUPublicEDKey": key]) == .invalid)
    }
    check(UpdateConfiguration(info: ["SUFeedURL": feed, "SUPublicEDKey": "invalid"]) == .invalid)
}
