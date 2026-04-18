#if DEBUG && canImport(UIKit)
import Foundation
import Network

final class CDPSession {
    private let connection: NWConnection
    private var buffer = Data()
    private var networkEnabled = false
    var onClose: (() -> Void)?

    init(connection: NWConnection) {
        self.connection = connection
    }

    func start() {
        receive()
    }

    func sendEvent(_ event: [String: Any]) {
        guard networkEnabled || isNonNetworkEvent(event) else { return }
        send(event)
    }

    // MARK: - Private

    private func isNonNetworkEvent(_ event: [String: Any]) -> Bool {
        guard let method = event["method"] as? String else { return true }
        return !method.hasPrefix("Network.")
    }

    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data, !data.isEmpty { self.buffer.append(data) }
            self.processFrames()
            if isComplete || error != nil {
                self.onClose?()
            } else {
                self.receive()
            }
        }
    }

    private func processFrames() {
        while let frame = WebSocketFramer.decode(buffer) {
            buffer = buffer.dropFirst(frame.bytesConsumed)
            switch frame.opcode {
            case 0x01, 0x02: handleMessage(frame.payload) // text/binary
            case 0x08: connection.cancel(); onClose?()    // close
            case 0x09: sendRaw(WebSocketFramer.encodePong(frame.payload)) // ping
            default: break
            }
        }
    }

    private func handleMessage(_ data: Data) {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let id = json["id"] as? Int,
              let method = json["method"] as? String else { return }

        let params = json["params"] as? [String: Any] ?? [:]
        route(id: id, method: method, params: params)
    }

    private func route(id: Int, method: String, params: [String: Any]) {
        switch method {
        case "Network.enable":
            networkEnabled = true
            reply(id: id)
        case "Network.disable":
            networkEnabled = false
            reply(id: id)
        case "Network.getResponseBody":
            handleGetResponseBody(id: id, params: params)
        case "Page.enable", "Page.disable",
             "Runtime.enable", "Runtime.disable",
             "Log.enable", "Log.disable",
             "Target.setAutoAttach",
             "Target.setDiscoverTargets",
             "Browser.getVersion",
             "Debugger.enable", "Debugger.disable",
             "Emulation.setScriptExecutionDisabled",
             "Performance.enable", "Performance.disable":
            reply(id: id)
        default:
            reply(id: id) // gracefully ack unknown commands
        }
    }

    private func handleGetResponseBody(id: Int, params: [String: Any]) {
        guard let requestId = params["requestId"] as? String else {
            reply(id: id, result: ["body": "", "base64Encoded": false])
            return
        }
        DispatchQueue.main.async {
            let entry = NetworkStore.shared.entries.first { $0.id.uuidString == requestId }
            let body = entry?.prettyResponseBody ?? ""
            self.reply(id: id, result: ["body": body, "base64Encoded": false])
        }
    }

    private func reply(id: Int, result: [String: Any] = [:]) {
        send(["id": id, "result": result])
    }

    private func send(_ obj: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: obj),
              let text = String(data: data, encoding: .utf8) else { return }
        sendRaw(WebSocketFramer.encodeText(text))
    }

    private func sendRaw(_ data: Data) {
        connection.send(content: data, completion: .idempotent)
    }
}
#endif
