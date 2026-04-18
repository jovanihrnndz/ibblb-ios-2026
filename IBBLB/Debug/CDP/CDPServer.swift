#if DEBUG && canImport(UIKit)
import Foundation
import Network

final class CDPServer {
    static let shared = CDPServer()

    private var listener: NWListener?
    private var sessions: [ObjectIdentifier: CDPSession] = [:]
    private let serverQueue = DispatchQueue(label: "com.ibblb.cdp", qos: .utility)
    let port: UInt16 = 9222
    let targetID = "ibblb-main"

    private init() {}

    func start() {
        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true
        guard let l = try? NWListener(using: params, on: NWEndpoint.Port(rawValue: port)!) else {
            print("[CDP] Failed to create listener on port \(port)")
            return
        }
        listener = l
        l.newConnectionHandler = { [weak self] conn in self?.accept(conn) }
        l.stateUpdateHandler = { [port] state in
            if case .ready = state {
                print("""
                ┌─────────────────────────────────────────────────┐
                │  CDP Server on port \(port)                        │
                │  Chrome → chrome://inspect → Configure...       │
                │  Add: localhost:\(port)                              │
                └─────────────────────────────────────────────────┘
                """)
            }
        }
        l.start(queue: serverQueue)
    }

    func broadcastEvent(_ event: [String: Any]) {
        serverQueue.async { [weak self] in
            self?.sessions.values.forEach { $0.sendEvent(event) }
        }
    }

    // MARK: - Connection handling

    private func accept(_ conn: NWConnection) {
        conn.start(queue: serverQueue)
        readHTTPRequest(conn, buffer: Data())
    }

    private func readHTTPRequest(_ conn: NWConnection, buffer: Data) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 8192) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            var buf = buffer
            if let data { buf.append(data) }

            guard let text = String(data: buf, encoding: .utf8) else { conn.cancel(); return }

            if text.contains("\r\n\r\n") {
                self.handleHTTPRequest(conn, text: text)
            } else if !isComplete && error == nil {
                self.readHTTPRequest(conn, buffer: buf)
            } else {
                conn.cancel()
            }
        }
    }

    private func handleHTTPRequest(_ conn: NWConnection, text: String) {
        let lines = text.components(separatedBy: "\r\n")
        let requestLine = lines.first ?? ""

        if text.range(of: "Upgrade: websocket", options: .caseInsensitive) != nil {
            let keyLine = lines.first { $0.lowercased().hasPrefix("sec-websocket-key:") } ?? ""
            let key = keyLine.components(separatedBy: ":").dropFirst().joined(separator: ":").trimmingCharacters(in: .whitespaces)
            upgradeToWebSocket(conn, key: key)
            return
        }

        if requestLine.contains("/json/version") {
            sendHTTP(conn, body: versionJSON())
        } else if requestLine.contains("/json") {
            sendHTTP(conn, body: targetListJSON())
        } else {
            let r = "HTTP/1.1 404 Not Found\r\nContent-Length: 0\r\n\r\n"
            conn.send(content: Data(r.utf8), completion: .contentProcessed { _ in conn.cancel() })
        }
    }

    private func upgradeToWebSocket(_ conn: NWConnection, key: String) {
        let accept = WebSocketFramer.acceptKey(for: key)
        let response = "HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: \(accept)\r\n\r\n"
        conn.send(content: Data(response.utf8), completion: .contentProcessed { [weak self] _ in
            guard let self else { return }
            let session = CDPSession(connection: conn)
            let key = ObjectIdentifier(session)
            self.sessions[key] = session
            session.onClose = { [weak self] in
                self?.serverQueue.async { self?.sessions.removeValue(forKey: key) }
            }
            session.start()
        })
    }

    private func sendHTTP(_ conn: NWConnection, body: String) {
        let bodyData = Data(body.utf8)
        let header = "HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nAccess-Control-Allow-Origin: *\r\nContent-Length: \(bodyData.count)\r\n\r\n"
        var response = Data(header.utf8)
        response.append(bodyData)
        conn.send(content: response, completion: .contentProcessed { _ in conn.cancel() })
    }

    // MARK: - CDP target descriptors

    private func versionJSON() -> String {
        """
        {
          "Browser": "IBBLB/1.0",
          "Protocol-Version": "1.3",
          "webSocketDebuggerUrl": "ws://localhost:\(port)/devtools/browser/\(targetID)"
        }
        """
    }

    private func targetListJSON() -> String {
        """
        [{
          "description": "IBBLB iOS App",
          "devtoolsFrontendUrl": "/devtools/inspector.html?ws=localhost:\(port)/devtools/page/\(targetID)",
          "id": "\(targetID)",
          "title": "IBBLB iOS App",
          "type": "page",
          "url": "ibblb://app",
          "webSocketDebuggerUrl": "ws://localhost:\(port)/devtools/page/\(targetID)"
        }]
        """
    }
}
#endif
