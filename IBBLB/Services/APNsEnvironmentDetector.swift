import Foundation

enum APNsEnvironment: String {
    case production
    case development
}

enum APNsEnvironmentDetector {

    static let environment: APNsEnvironment = {
        #if targetEnvironment(simulator)
        return .development
        #else
        guard let url = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url),
              let profile = parseProfile(data: data),
              let entitlements = profile["Entitlements"] as? [String: Any],
              let aps = entitlements["aps-environment"] as? String
        else {
            #if DEBUG
            print("⚠️ APNsEnvironmentDetector: could not read aps-environment, defaulting to production")
            #endif
            return .production
        }
        return aps == "development" ? .development : .production
        #endif
    }()

    private static func parseProfile(data: Data) -> [String: Any]? {
        guard let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8))
        else { return nil }
        let plistData = data.subdata(in: start.lowerBound..<end.upperBound)
        return try? PropertyListSerialization.propertyList(
            from: plistData, options: [], format: nil
        ) as? [String: Any]
    }
}
