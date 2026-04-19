import SwiftUI
#if canImport(MapKit)
import MapKit
#endif

struct EventDetailView: View {
    let event: Event
    @State private var showingCalendarAlert = false
    @State private var calendarAlertMessage = ""
    @State private var calendarAlertIsSuccess = false
    @State private var showingPermissionAlert = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                // Hero Image
                if let imageUrl = event.imageUrl {
                    AsyncImage(url: URL(string: imageUrl)) { image in
                        image.resizable()
                            .aspectRatio(16/9, contentMode: .fill)
                    } placeholder: {
                        Color.gray.opacity(0.3)
                    }
                    .frame(maxWidth: .infinity)
                    .clipped()
                } else {
                    Color.accentColor.opacity(0.1)
                        .frame(maxWidth: .infinity)
                        .aspectRatio(16/9, contentMode: .fill)
                }

                VStack(alignment: .leading, spacing: 20) {
                    // Header
                    VStack(alignment: .leading, spacing: 8) {
                        Text(event.title)
                            .font(.title)
                            .fontWeight(.bold)

                        HStack(spacing: 16) {
                            labelValue(
                                icon: "calendar",
                                value: event.startDate.formatted(date: .long, time: .shortened)
                            )

                            if let location = event.location {
                                Button(action: openInMaps) {
                                    labelValue(icon: "mappin.and.ellipse", value: location)
                                }
                                .buttonStyle(PlainButtonStyle())
                            }
                        }
                    }

                    Divider()

                    // Description
                    if let description = event.description {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Detalles")
                                .font(.headline)
                            Text(description)
                                .font(.body)
                                .foregroundStyle(.secondary)
                                .lineSpacing(4)
                        }
                    }

                    // Add to Calendar button
                    Button(action: addToCalendar) {
                        HStack(spacing: 8) {
                            Image(systemName: "calendar.badge.plus")
                                .font(.system(size: 15, weight: .semibold))
                            Text("Agregar al calendario")
                                .font(.system(size: 15, weight: .semibold))
                        }
                        .foregroundStyle(Color.accentColor)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color.accentColor.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    Spacer(minLength: 20)

                    // Registration
                    if let registrationURL = event.registrationURL {
                        Link(destination: registrationURL) {
                            Text("Registrarse para este evento")
                                .font(.headline)
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(24)
            }
        }
        .navigationTitle("Evento")
        #if !os(macOS)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                ShareLink(item: eventShareText) {
                    Image(systemName: "square.and.arrow.up")
                }
            }
        }
        #endif
        .alert(calendarAlertIsSuccess ? "Éxito" : "Error", isPresented: $showingCalendarAlert) {
        } message: {
            Text(calendarAlertMessage)
        }
        .alert("Acceso al calendario denegado", isPresented: $showingPermissionAlert) {
            Button("Abrir Configuración") {
                #if canImport(UIKit)
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
                #endif
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Permite el acceso al calendario en Configuración para agregar eventos.")
        }
    }

    // MARK: - Share

    private var eventShareText: String {
        var parts: [String] = [event.title]
        parts.append(event.startDate.formatted(date: .long, time: .shortened))
        if let location = event.location { parts.append(location) }
        if let description = event.description, !description.isEmpty { parts.append("\n\(description)") }
        return parts.joined(separator: "\n")
    }

    // MARK: - Calendar

    private func addToCalendar() {
        Task {
            do {
                try await CalendarManager.shared.addEvent(
                    title: event.title,
                    startDate: event.startDate,
                    endDate: event.endDate,
                    location: event.location,
                    notes: event.description
                )
                calendarAlertIsSuccess = true
                calendarAlertMessage = "El evento se ha agregado a tu calendario."
                showingCalendarAlert = true
            } catch CalendarManager.CalendarError.accessDenied {
                showingPermissionAlert = true
            } catch CalendarManager.CalendarError.accessRestricted {
                calendarAlertIsSuccess = false
                calendarAlertMessage = "El acceso al calendario está restringido en este dispositivo."
                showingCalendarAlert = true
            } catch {
                calendarAlertIsSuccess = false
                calendarAlertMessage = error.localizedDescription
                showingCalendarAlert = true
            }
        }
    }

    // MARK: - Maps

    private func openInMaps() {
        guard let location = event.location else { return }
        #if canImport(MapKit)
        Task {
            do {
                let request = MKLocalSearch.Request()
                request.naturalLanguageQuery = location
                let search = MKLocalSearch(request: request)
                let response = try await search.start()
                if let mapItem = response.mapItems.first {
                    mapItem.name = event.title
                    mapItem.openInMaps(launchOptions: [
                        MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving
                    ])
                } else {
                    openMapsWithQuery(location)
                }
            } catch {
                openMapsWithQuery(location)
            }
        }
        #else
        openMapsWithQuery(location)
        #endif
    }

    private func openMapsWithQuery(_ query: String) {
        let encodedAddress = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        #if canImport(UIKit)
        if let url = URL(string: "http://maps.apple.com/?q=\(encodedAddress)") {
            Task { @MainActor in await UIApplication.shared.open(url) }
        }
        #else
        if let url = URL(string: "https://maps.google.com/?q=\(encodedAddress)") { _ = url }
        #endif
    }

    private func labelValue(icon: String, value: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .foregroundStyle(Color.accentColor)
            Text(value)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }
}
