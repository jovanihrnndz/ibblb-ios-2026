#if DEBUG && canImport(UIKit)
import Foundation
import Combine

/// Bridges NetworkStore → Chrome DevTools Protocol Network domain events.
@MainActor
final class CDPNetworkDomain {
    static let shared = CDPNetworkDomain()
    private var cancellables = Set<AnyCancellable>()
    private var knownIDs = Set<UUID>()

    private init() {}

    func start() {
        NetworkStore.shared.$entries
            .receive(on: DispatchQueue.main)
            .sink { [weak self] entries in self?.processEntries(entries) }
            .store(in: &cancellables)
    }

    private func processEntries(_ entries: [NetworkEntry]) {
        for entry in entries {
            emitIfNeeded(entry)
        }
    }

    private func emitIfNeeded(_ entry: NetworkEntry) {
        let isNew = !knownIDs.contains(entry.id)

        switch entry.status {
        case .pending where isNew:
            knownIDs.insert(entry.id)
            emitRequestWillBeSent(entry)

        case .success where knownIDs.contains(entry.id),
             .failure where knownIDs.contains(entry.id):
            emitResponseReceived(entry)
            emitLoadingFinished(entry)
            knownIDs.remove(entry.id) // stop re-emitting

        default:
            break
        }
    }

    // MARK: - CDP events

    private func emitRequestWillBeSent(_ entry: NetworkEntry) {
        let headers: [String: String] = entry.requestHeaders
        var requestObj: [String: Any] = [
            "url": entry.url,
            "method": entry.method,
            "headers": headers,
            "initialPriority": "High",
            "referrerPolicy": "strict-origin-when-cross-origin"
        ]
        if let body = entry.requestBody, let str = String(data: body, encoding: .utf8) {
            requestObj["postData"] = str
        }

        let event: [String: Any] = [
            "method": "Network.requestWillBeSent",
            "params": [
                "requestId": entry.id.uuidString,
                "loaderId": "ibblb-loader",
                "documentURL": "ibblb://app",
                "request": requestObj,
                "timestamp": ProcessInfo.processInfo.systemUptime,
                "wallTime": entry.startTime.timeIntervalSince1970,
                "initiator": ["type": "script"],
                "type": "Fetch"
            ]
        ]
        CDPServer.shared.broadcastEvent(event)
    }

    private func emitResponseReceived(_ entry: NetworkEntry) {
        guard let response = entry.response else { return }

        var headers: [String: String] = [:]
        for (key, value) in response.allHeaderFields {
            headers["\(key)"] = "\(value)"
        }

        let responseObj: [String: Any] = [
            "url": entry.url,
            "status": response.statusCode,
            "statusText": HTTPURLResponse.localizedString(forStatusCode: response.statusCode),
            "headers": headers,
            "mimeType": response.mimeType ?? "application/json",
            "connectionId": 0,
            "encodedDataLength": entry.responseData?.count ?? 0,
            "timing": [
                "requestTime": entry.startTime.timeIntervalSince1970,
                "receiveHeadersEnd": (entry.duration ?? 0) * 1000
            ]
        ]

        let event: [String: Any] = [
            "method": "Network.responseReceived",
            "params": [
                "requestId": entry.id.uuidString,
                "loaderId": "ibblb-loader",
                "timestamp": ProcessInfo.processInfo.systemUptime,
                "type": "Fetch",
                "response": responseObj
            ]
        ]
        CDPServer.shared.broadcastEvent(event)
    }

    private func emitLoadingFinished(_ entry: NetworkEntry) {
        let encodedLen = entry.responseData?.count ?? 0

        switch entry.status {
        case .failure(let msg):
            let event: [String: Any] = [
                "method": "Network.loadingFailed",
                "params": [
                    "requestId": entry.id.uuidString,
                    "timestamp": ProcessInfo.processInfo.systemUptime,
                    "type": "Fetch",
                    "errorText": msg,
                    "canceled": false
                ]
            ]
            CDPServer.shared.broadcastEvent(event)

        default:
            let event: [String: Any] = [
                "method": "Network.loadingFinished",
                "params": [
                    "requestId": entry.id.uuidString,
                    "timestamp": ProcessInfo.processInfo.systemUptime,
                    "encodedDataLength": encodedLen
                ]
            ]
            CDPServer.shared.broadcastEvent(event)
        }
    }
}
#endif
