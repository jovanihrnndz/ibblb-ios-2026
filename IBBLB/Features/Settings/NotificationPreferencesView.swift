import SwiftUI

struct NotificationPreferencesView: View {
    @Binding var preferences: NotificationPreferences
    var onConfirm: (() -> Void)? = nil
    var showConfirmButton: Bool = false

    var body: some View {
        Form {
            Section {
                Toggle("Nuevos Sermones", isOn: $preferences.sermonsEnabled)
                Toggle("Nuevos Eventos", isOn: $preferences.eventsEnabled)
                Toggle("Transmisión en Vivo", isOn: $preferences.livestreamEnabled)
            } header: {
                Text("Notificaciones")
            } footer: {
                Text("Elige qué notificaciones deseas recibir.")
                    .font(.caption)
            }

            if showConfirmButton {
                Section {
                    Button("Continuar") {
                        onConfirm?()
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                }
            }
        }
        .navigationTitle("Notificaciones")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}
