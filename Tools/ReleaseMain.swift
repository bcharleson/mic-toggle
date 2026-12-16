import Foundation

@main struct ReleaseMain {
    static func main() {
        do {
            let env = ProcessInfo.processInfo.environment
            guard let feed = env["SPARKLE_FEED_URL"], let key = env["SPARKLE_PUBLIC_ED_KEY"],
                  UpdateConfiguration(info: ["SUFeedURL": feed, "SUPublicEDKey": key]) == .ready,
                  key != "PUAXw+hDiVqStwqnTRt+vJyYLM8uxJaMwM1V8Sr0Zgw=" else {
                throw ReleaseCheck.Failure("Provide a valid HTTPS feed and the release public key. The RFC test fixture is prohibited.")
            }
            let args = Array(CommandLine.arguments.dropFirst())
            if args == ["--configuration"] { return }
            guard args.count == 4, let previous = Int(args[0]) else {
                throw ReleaseCheck.Failure("Expected previous build, ZIP, appcast and archived plist.")
            }
            func data(_ path: String) throws -> Data { try Data(contentsOf: URL(fileURLWithPath: path)) }
            guard let info = try PropertyListSerialization.propertyList(from: data(args[3]), format: nil) as? [String: Any] else {
                throw ReleaseCheck.Failure("Invalid Info.plist.")
            }
            try ReleaseCheck.validate(info: info, previous: previous, feed: feed, key: key,
                filename: URL(fileURLWithPath: args[1]).lastPathComponent,
                archive: data(args[1]), xml: data(args[2]))
            print("Release metadata and ZIP signature verified offline. Check Developer ID and notarization separately.")
        } catch {
            FileHandle.standardError.write(Data("Release check failed. \(error.localizedDescription)\n".utf8))
            exit(1)
        }
    }
}
