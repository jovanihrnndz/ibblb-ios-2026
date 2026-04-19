#if DEBUG && canImport(UIKit)
import Foundation

final class NetworkLoggingProtocol: URLProtocol, @unchecked Sendable {

    nonisolated private static let handledKey = "NetworkLoggingProtocol.handled"
    private nonisolated(unsafe) var entryID: UUID?
    private nonisolated(unsafe) var dataTask: URLSessionDataTask?
    private nonisolated(unsafe) var responseData = Data()

    nonisolated override class func canInit(with request: URLRequest) -> Bool {
        URLProtocol.property(forKey: handledKey, in: request) == nil
    }

    nonisolated override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    nonisolated override func startLoading() {
        let mutableRequest = (request as NSURLRequest).mutableCopy() as! NSMutableURLRequest
        URLProtocol.setProperty(true, forKey: Self.handledKey, in: mutableRequest)

        let capturedRequest = request
        Task { @MainActor in
            let entry = NetworkEntry(request: capturedRequest)
            self.entryID = entry.id
            NetworkStore.shared.add(entry)
        }

        let config = URLSessionConfiguration.default
        let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        dataTask = session.dataTask(with: mutableRequest as URLRequest)
        dataTask?.resume()
    }

    nonisolated override func stopLoading() {
        dataTask?.cancel()
    }
}

extension NetworkLoggingProtocol: URLSessionDataDelegate {

    nonisolated func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        responseData.append(data)
        client?.urlProtocol(self, didLoad: data)
    }

    nonisolated func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping @Sendable (URLSession.ResponseDisposition) -> Void
    ) {
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        completionHandler(.allow)
    }

    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let captured = responseData
        let http = task.response as? HTTPURLResponse
        let id = entryID

        if let error {
            client?.urlProtocol(self, didFailWithError: error)
            Task { @MainActor in
                guard let id else { return }
                NetworkStore.shared.update(id: id) {
                    $0.response = http
                    $0.duration = Date().timeIntervalSince($0.startTime)
                    $0.status = .failure(error.localizedDescription)
                }
            }
        } else {
            client?.urlProtocolDidFinishLoading(self)
            Task { @MainActor in
                guard let id else { return }
                NetworkStore.shared.update(id: id) {
                    $0.response = http
                    $0.responseData = captured
                    $0.duration = Date().timeIntervalSince($0.startTime)
                    $0.status = .success(http?.statusCode ?? 0)
                }
            }
        }
    }
}
#endif
