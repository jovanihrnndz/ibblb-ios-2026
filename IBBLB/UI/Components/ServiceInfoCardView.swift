//
//  ServiceInfoCardView.swift
//  IBBLB
//
//  Church service info card with address, times, and contact.
//

import SwiftUI
#if canImport(MapKit)
import MapKit
#endif

struct ServiceInfoCardView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    // MARK: - Church Info Constants

    private let churchName = "Iglesia Bautista Bíblica de Long Beach"
    private let address = "3824 Woodruff Ave, Long Beach, CA 90808"
    private let sundayTime = "Domingo 12:00 PM"
    private let thursdayTime = "Jueves 7:30 PM"
    private let phone = "(562) 912-7107"
    private let email = "info@ibblb.org"

    private var isRegularWidth: Bool {
        horizontalSizeClass == .regular
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            // Header
            HStack(spacing: 10) {
                Image(systemName: "info.circle.fill")
                    .font(.title2)
                    .foregroundStyle(Color.accentColor)

                Text("Información de la Iglesia")
                    .font(.headline)
                    .fontWeight(.bold)
                    .foregroundStyle(.primary)

                Spacer()
            }

            Divider()

            // Address Row (Tappable)
            Button(action: openDirections) {
                infoRow(
                    icon: "mappin.and.ellipse",
                    title: "Dirección",
                    value: address,
                    tappable: true
                )
            }
            .buttonStyle(PlainButtonStyle())

            // Service Times
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                        Image(systemName: "clock.fill")
                            .font(.body)
                            .foregroundStyle(Color.accentColor)
                        .frame(width: 24)

                    Text("Horarios de Servicio")
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundStyle(.primary)
                }

                VStack(alignment: .leading, spacing: 4) {
                    timeRow(day: "Domingo", time: "12:00 PM", label: "Servicio de Predicación")
                    timeRow(day: "Domingo", time: "11:00 AM", label: "Escuela Dominical")
                    timeRow(day: "Jueves", time: "7:30 PM", label: "Estudio Bíblico")
                }
                .padding(.leading, 34)
            }

            // Contact Section
            VStack(alignment: .leading, spacing: 12) {
                // Phone
                Button(action: callPhone) {
                    HStack(spacing: 10) {
                        Image(systemName: "phone.fill")
                            .font(.body)
                            .foregroundStyle(Color.accentColor)
                            .frame(width: 24)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Teléfono")
                                .font(.subheadline)
                                .fontWeight(.semibold)
                                .foregroundStyle(.primary)
                            Text(phone)
                                .font(.subheadline)
                                .foregroundStyle(Color.accentColor)
                        }

                        Spacer()

                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(PlainButtonStyle())

                // Email
                Button(action: sendEmail) {
                    HStack(spacing: 10) {
                        Image(systemName: "envelope.fill")
                            .font(.body)
                            .foregroundStyle(Color.accentColor)
                            .frame(width: 24)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Correo Electrónico")
                                .font(.subheadline)
                                .fontWeight(.semibold)
                                .foregroundStyle(.primary)
                            Text(email)
                                .font(.subheadline)
                                .foregroundStyle(Color.accentColor)
                        }

                        Spacer()

                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
        .padding(20)
        .background(Color(.systemBackground))
        .clipShape(.rect(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color(.systemGray4), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.05), radius: 10, x: 0, y: 4)
    }

    // MARK: - Subviews

    private func infoRow(icon: String, title: String, value: String, tappable: Bool = false) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.body)
                .foregroundStyle(Color.accentColor)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(.primary)
                Text(value)
                    .font(.subheadline)
                    .foregroundStyle(tappable ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.secondary))
                    .multilineTextAlignment(.leading)
            }

            Spacer()

            if tappable {
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func timeRow(day: String, time: String, label: String) -> some View {
        HStack(spacing: 0) {
            Circle()
                .fill(Color.accentColor.opacity(0.5))
                .frame(width: 6, height: 6)
                .padding(.trailing, 8)

            Text("\(day) \(time)")
                .font(.subheadline)
                .fontWeight(.medium)
                .foregroundStyle(.primary)

            Text(" — ")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Text(label)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Actions

    private func openDirections() {
        #if canImport(MapKit)
        Task {
            do {
                let request = MKLocalSearch.Request()
                request.naturalLanguageQuery = address

                let search = MKLocalSearch(request: request)
                let response = try await search.start()

                if let mapItem = response.mapItems.first {
                    mapItem.name = churchName
                    mapItem.openInMaps(launchOptions: [
                        MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving
                    ])
                } else {
                    openMapsWithQuery(address)
                }
            } catch {
                openMapsWithQuery(address)
            }
        }
        #endif
    }

    private func openMapsWithQuery(_ query: String) {
        #if canImport(UIKit)
        let encodedAddress = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        if let url = URL(string: "http://maps.apple.com/?q=\(encodedAddress)") {
            UIApplication.shared.open(url)
        }
        #endif
    }

    private func callPhone() {
        #if canImport(UIKit)
        let cleanedPhone = phone.replacingOccurrences(of: "[^0-9]", with: "", options: NSString.CompareOptions.regularExpression)
        if let url = URL(string: "tel://\(cleanedPhone)") {
            UIApplication.shared.open(url)
        }
        #endif
    }

    private func sendEmail() {
        #if canImport(UIKit)
        if let url = URL(string: "mailto:\(email)") {
            UIApplication.shared.open(url)
        }
        #endif
    }
}

#if canImport(UIKit)
    #Preview {
        ServiceInfoCardView()
            .padding()
            .background(Color(.systemGroupedBackground))
    }
#endif
