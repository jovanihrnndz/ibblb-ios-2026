import Foundation

struct Event: Decodable, Identifiable, Hashable {
    let id: String
    let title: String
    let startDate: Date
    let endDate: Date?
    let location: String?
    let imageUrl: String?
    let description: String?
    let registrationEnabled: Bool?
    let registrationUrl: String?
    
    enum CodingKeys: String, CodingKey {
        case id = "_id"
        case title
        case startDate
        case endDate
        case location
        case imageUrl
        case description
        case registrationEnabled
        case registrationUrl
    }

    var registrationURL: URL? {
        guard let registrationUrl else { return nil }

        let trimmed = registrationUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http" else {
            return nil
        }

        return url
    }
}
