#if DEBUG && canImport(UIKit)
import SwiftUI
import UIKit

extension UIWindow {
    open override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        super.motionEnded(motion, with: event)
        guard motion == .motionShake else { return }
        NotificationCenter.default.post(name: .deviceDidShake, object: nil)
    }
}

extension Notification.Name {
    static let deviceDidShake = Notification.Name("DeviceDidShake")
}

struct DebugOverlayModifier: ViewModifier {
    @State private var showInspector = false

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: .deviceDidShake)) { _ in
                showInspector = true
            }
            .sheet(isPresented: $showInspector) {
                NetworkInspectorView()
            }
    }
}

extension View {
    func withDebugOverlay() -> some View {
        modifier(DebugOverlayModifier())
    }
}
#endif
