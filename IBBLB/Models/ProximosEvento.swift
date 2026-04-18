import Foundation

struct ProximosEvento: Decodable, Identifiable, Hashable {
    let id: String
    let youtubeId: String
    let title: String
    let description: String?
    let date: Date?
    let thumbnailUrl: String?
    let slug: String?

    enum CodingKeys: String, CodingKey {
        case id
        case youtubeId
        case title
        case description
        case date
        case thumbnailUrl
        case slug
    }

    var playbackVideoId: String {
        youtubeId
    }

    var thumbnailCandidates: [URL] {
        var candidates = YouTubeThumbnail.fallbackURLs(videoId: youtubeId)

        if let thumbnailUrl, let url = URL(string: thumbnailUrl), !candidates.contains(url) {
            candidates.append(url)
        }

        return candidates
    }
}
