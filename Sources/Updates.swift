import Foundation
import Combine

enum UpdateConfiguration: Equatable {
    case missing, invalid, ready

    init(info: [String: Any]) {
        guard let feed = info["SUFeedURL"] as? String, !feed.isEmpty,
              let key = info["SUPublicEDKey"] as? String, !key.isEmpty else {
            self = .missing
            return
        }
        guard let url = URLComponents(string: feed), url.scheme?.lowercased() == "https",
              url.url != nil, url.host?.isEmpty == false, url.user == nil, url.password == nil, url.fragment == nil,
              !feed.contains(where: { $0.isWhitespace }), !feed.contains("$("),
              let bytes = Data(base64Encoded: key), bytes.count == 32,
              bytes.base64EncodedString() == key, bytes.contains(where: { $0 != 0 })
        else { self = .invalid; return }
        self = .ready
    }
}

@MainActor protocol UpdateDriver: AnyObject {
    var automatic: Bool { get set }
    var canCheck: Bool { get }
    var lastCheck: Date? { get }
    func start() throws
    func check()
}

@MainActor final class Updates: ObservableObject {
    enum Status: Equatable {
        case unavailable(String), idle, checking, available(String), noUpdate, failed(String)
    }
    @Published private(set) var status: Status = .idle
    @Published private(set) var automatic = false
    @Published private(set) var lastCheck: Date?
    @Published private(set) var canCheck = false
    private var driver: UpdateDriver?
    var enabled: Bool { driver != nil }
    var menuChanged: (() -> Void)?

    var available: Bool {
        if case .available = status { return true }
        return false
    }

    var message: String {
        switch status {
        case .unavailable(let reason), .failed(let reason): return reason
        case .idle: return "Check for new versions of Mic Toggle."
        case .checking: return "Checking for updates…"
        case .available(let version): return "Mic Toggle \(version) is available."
        case .noUpdate: return "No compatible update was found."
        }
    }

    func start(_ config: UpdateConfiguration, makeDriver: () -> UpdateDriver) {
        guard driver == nil else { return }
        switch config {
        case .missing:
            status = .unavailable("Updates aren’t configured. This build needs a release feed and a public signing key.")
        case .invalid:
            status = .unavailable("Invalid update configuration. Check the HTTPS feed and public signing key.")
        case .ready:
            let service = makeDriver()
            do {
                try service.start()
                driver = service
                status = .idle
            } catch {
                status = .unavailable("Updates couldn’t start. " + error.localizedDescription)
            }
        }
        sync()
    }

    func sync() {
        canCheck = driver?.canCheck == true && status != .checking
        automatic = driver?.automatic == true
        lastCheck = driver?.lastCheck
        menuChanged?()
    }

    func setAutomatic(_ value: Bool) {
        guard let driver, value != driver.automatic else { return }
        driver.automatic = value
        sync()
    }

    func check() {
        guard let driver, driver.canCheck, status != .checking else { return }
        if !available { status = .checking }
        driver.check()
        sync()
    }

    func found(_ version: String) {
        status = .available(version)
        sync()
    }

    func dismissReminder() {
        if available { status = .idle }
        sync()
    }

    func finished(error: Error? = nil, noUpdate: Bool = false) {
        if noUpdate {
            status = .noUpdate
        } else if let error {
            let failure = error as NSError
            let cause = failure.userInfo[NSUnderlyingErrorKey] as? NSError ?? failure
            if cause.domain == NSURLErrorDomain && cause.code == NSURLErrorNotConnectedToInternet {
                status = .failed("You’re offline. Reconnect and check again.")
            } else if cause.domain == NSURLErrorDomain && cause.code == NSURLErrorCancelled {
                status = .idle
            } else {
                status = .failed("Update failed. " + error.localizedDescription)
            }
        } else {
            status = .idle
        }
        sync()
    }
}
