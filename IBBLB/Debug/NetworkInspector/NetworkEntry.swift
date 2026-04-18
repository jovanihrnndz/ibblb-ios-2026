#if DEBUG && canImport(UIKit)
import Foundation

struct NetworkEntry: Identifiable, Sendable {
    let id: UUID
    let request: URLRequest
    let startTime: Date
    var response: HTTPURLResponse?
    var responseData: Data?
    var requestBody: Data?
    var error: Error?
    var duration: TimeInterval?
    var status: EntryStatus

    enum EntryStatus: Sendable {
        case pending
        case success(Int)
        case failure(String)
    }

    init(request: URLRequest) {
        self.id = UUID()
        self.request = request
        self.requestBody = request.httpBody
        self.startTime = Date()
        self.status = .pending
    }

    var method: String { request.httpMethod ?? "GET" }
    var url: String { request.url?.absoluteString ?? "" }
    var host: String { request.url?.host ?? "" }
    var path: String { request.url?.path ?? "/" }

    var statusCode: Int? {
        if case .success(let code) = status { return code }
        return response?.statusCode
    }

    var formattedDuration: String {
        guard let d = duration else { return "..." }
        if d < 1 { return "\(Int(d * 1000))ms" }
        return String(format: "%.2fs", d)
    }

    var prettyResponseBody: String {
        guard let data = responseData else { return "" }
        if let json = try? JSONSerialization.jsonObject(with: data),
           let pretty = try? JSONSerialization.data(withJSONObject: json, options: .prettyPrinted),
           let string = String(data: pretty, encoding: .utf8) {
            return string
        }
        return String(data: data, encoding: .utf8) ?? "<binary \(data.count) bytes>"
    }

    var prettyRequestBody: String {
        guard let data = requestBody else { return "" }
        if let json = try? JSONSerialization.jsonObject(with: data),
           let pretty = try? JSONSerialization.data(withJSONObject: json, options: .prettyPrinted),
           let string = String(data: pretty, encoding: .utf8) {
            return string
        }
        return String(data: data, encoding: .utf8) ?? "<binary \(data.count) bytes>"
    }

    var responseHeaders: [String: String] { (response?.allHeaderFields as? [String: String]) ?? [:] }
    var requestHeaders: [String: String] { request.allHTTPHeaderFields ?? [:] }
}
#endif
