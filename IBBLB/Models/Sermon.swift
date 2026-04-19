import Foundation

struct Sermon: Decodable, Identifiable, Hashable {
    let id: String
    let title: String
    let speaker: String?
    let date: Date?
    let thumbnailUrl: String?
    let youtubeVideoId: String?
    let audioUrl: String?
    let tags: [String]?
    let slug: String?
    let playlistId: String?
    let playlistName: String?

    enum CodingKeys: String, CodingKey {
        case id
        case title
        case speaker
        case date
        case thumbnailUrl
        case youtubeVideoId = "youtubeId"
        case audioUrl
        case tags
        case slug
        case playlistId   = "playlist_id"
        case playlistName = "playlist_name"
    }
    
    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
    
    static func == (lhs: Sermon, rhs: Sermon) -> Bool {
        lhs.id == rhs.id
    }
}
