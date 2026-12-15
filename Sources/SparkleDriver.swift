import Sparkle

@MainActor final class SparkleDriver: NSObject, UpdateDriver, SPUUpdaterDelegate, @preconcurrency SPUStandardUserDriverDelegate {
    private weak var model: Updates?
    private lazy var controller = SPUStandardUpdaterController(startingUpdater: false,
        updaterDelegate: self, userDriverDelegate: self)
    private var observations: [NSKeyValueObservation] = []

    init(_ model: Updates) { self.model = model }

    func start() throws {
        let updater = controller.updater
        try updater.start()
        observations = [
            updater.observe(\.canCheckForUpdates) { [weak self] _, _ in
                Task { @MainActor in self?.model?.sync() }
            },
            updater.observe(\.automaticallyChecksForUpdates) { [weak self] _, _ in
                Task { @MainActor in self?.model?.sync() }
            },
            updater.observe(\.lastUpdateCheckDate) { [weak self] _, _ in
                Task { @MainActor in self?.model?.sync() }
            }
        ]
    }

    var automatic: Bool {
        get { controller.updater.automaticallyChecksForUpdates }
        set { controller.updater.automaticallyChecksForUpdates = newValue }
    }
    var canCheck: Bool { controller.updater.canCheckForUpdates }
    var lastCheck: Date? { controller.updater.lastUpdateCheckDate }
    func check() { controller.checkForUpdates(nil) }

    // Scheduled updates wait for the menu item. Manual checks use Sparkle's UI.
    var supportsGentleScheduledUpdateReminders: Bool { true }
    func standardUserDriverShouldHandleShowingScheduledUpdate(_ update: SUAppcastItem,
                                                              andInImmediateFocus immediateFocus: Bool) -> Bool {
        false
    }

    func standardUserDriverWillHandleShowingUpdate(_ handleShowingUpdate: Bool,
                                                  forUpdate update: SUAppcastItem, state: SPUUserUpdateState) {
        model?.found(update.displayVersionString)
    }

    func standardUserDriverWillFinishUpdateSession() { model?.dismissReminder() }

    func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: Error?) {
        let failure = error as NSError?
        let noUpdate = failure?.domain == SUSparkleErrorDomain && failure?.code == Int(SUError.noUpdateError.rawValue)
        model?.finished(error: error, noUpdate: noUpdate)
    }
}
