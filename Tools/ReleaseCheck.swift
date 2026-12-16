import Foundation
import CryptoKit

// Read-only checks for the direct-download ZIP and its appcast entry.
enum ReleaseCheck {
    struct Failure: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }
    static let namespace = "http://www.andymatuschak.org/xml-namespaces/sparkle"

    static func validate(info: [String: Any], previous: Int, feed: String, key: String,
                         filename: String, archive: Data, xml: Data) throws {
        guard info["CFBundleIdentifier"] as? String == "local.mictoggle.MicToggle",
              info["SUVerifyUpdateBeforeExtraction"] as? Bool == true,
              info["SUEnableAutomaticChecks"] as? Bool == false,
              info["SUAllowsAutomaticUpdates"] as? Bool == false else {
            throw Failure("Unexpected bundle identifier or update policy.")
        }
        guard UpdateConfiguration(info: info) == .ready,
              info["SUFeedURL"] as? String == feed, info["SUPublicEDKey"] as? String == key,
              let publicData = Data(base64Encoded: key) else {
            throw Failure("Missing or mismatched feed or public key.")
        }
        guard let build = info["CFBundleVersion"] as? String, let number = Int(build),
              previous >= 3, number > previous, String(number) == build,
              let version = info["CFBundleShortVersionString"] as? String,
              version.range(of: #"^[0-9]+\.[0-9]+\.[0-9]+$"#, options: .regularExpression) != nil,
              filename == "MicToggle-\(version)-macOS-universal.zip" else {
            throw Failure("Check the build number, display version and ZIP name.")
        }
        let doc = try XMLDocument(data: xml, options: [.nodeLoadExternalEntitiesNever])
        guard doc.dtd == nil, doc.rootElement()?.name == "rss",
              let channels = doc.rootElement()?.elements(forName: "channel"), channels.count == 1 else {
            throw Failure("Expected a single RSS channel.")
        }
        let items = channels[0].elements(forName: "item")
        func value(_ item: XMLElement, _ name: String) -> String? {
            let nodes = item.elements(forLocalName: name, uri: namespace)
            return nodes.count == 1 ? nodes[0].stringValue : nil
        }
        guard let latest = items.first, value(latest, "version") == build,
              value(latest, "shortVersionString") == version,
              items.dropFirst().allSatisfy({ (Int(value($0, "version") ?? "") ?? Int.max) < number }),
              latest.elements(forName: "enclosure").count == 1,
              let enclosure = latest.elements(forName: "enclosure").first else {
            throw Failure("Expected the new version first, with a single full download.")
        }
        let expected = "https://github.com/bcharleson/mic-toggle/releases/download/v\(version)/\(filename)"
        guard enclosure.attribute(forName: "url")?.stringValue == expected,
              enclosure.attribute(forName: "length")?.stringValue == String(archive.count) else {
            throw Failure("Unexpected enclosure URL or byte length.")
        }
        let verifier = try Curve25519.Signing.PublicKey(rawRepresentation: publicData)
        guard let encoded = enclosure.attribute(forLocalName: "edSignature", uri: namespace)?.stringValue,
              let signature = Data(base64Encoded: encoded), signature.count == 64,
              verifier.isValidSignature(signature, for: archive) else {
            throw Failure("Missing or invalid Ed25519 signature for the supplied file.")
        }
    }
}
