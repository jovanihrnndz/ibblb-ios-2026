import SwiftUI

struct ChurchView: View {
    var body: some View {
        NavigationStack {
            ZStack(alignment: .top) {
                ScrollView {
                    VStack(spacing: 0) {
                        // Space for banner
                        Color.clear.frame(height: 120)

                        VStack(spacing: 24) {
                            serviceTimesSection
                            locationSection
                            pastorSection
                            beliefsSection
                            connectSection
                        }
                        .padding(.horizontal, 16)
                        .padding(.bottom, 32)
                    }
                }
                .scrollIndicators(.hidden)
                .background(Color(.systemGroupedBackground))

                BannerView()
                    .frame(maxWidth: .infinity)
            }
            .ignoresSafeArea(edges: .top)
            #if !os(macOS)
            .toolbar(.hidden, for: .navigationBar)
            #endif
        }
    }

    // MARK: - Service Times

    private var serviceTimesSection: some View {
        ChurchSectionCard(title: "Horarios de Servicio", icon: "clock.fill") {
            VStack(spacing: 0) {
                ServiceTimeRow(day: "Jueves", time: "7:30 PM", label: "Estudio Bíblico")
                Divider().padding(.leading, 16)
                ServiceTimeRow(day: "Domingo", time: "11:00 AM", label: "Escuela Dominical")
                Divider().padding(.leading, 16)
                ServiceTimeRow(day: "Domingo", time: "12:00 PM", label: "Servicio de Predicación")
            }
        }
    }

    // MARK: - Location

    private var locationSection: some View {
        ChurchSectionCard(title: "Ubicación", icon: "mappin.circle.fill") {
            VStack(alignment: .leading, spacing: 12) {
                Text("3824 Woodruff Ave\nLong Beach, California")
                    .font(.subheadline)
                    .foregroundStyle(.primary)

                Button {
                    openMaps()
                } label: {
                    Label("Cómo llegar", systemImage: "arrow.triangle.turn.up.right.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }
            .padding(16)
        }
    }

    // MARK: - Pastor

    private var pastorSection: some View {
        ChurchSectionCard(title: "Nuestro Pastor", icon: "person.fill") {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 14) {
                    Image(systemName: "person.circle.fill")
                        .font(.system(size: 52))
                        .foregroundStyle(Color.accentColor.opacity(0.7))

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Pastor Luis Parada")
                            .font(.headline)
                        Text("& Rafaela Parada")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                Text("Más de 39 años en el ministerio, 34 años pastoreando la congregación de Long Beach. El Pastor Parada y su esposa fueron convertidos en la Iglesia Bautista Montecito Park bajo el Pastor Ezequiel Salazar.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
        }
    }

    // MARK: - Beliefs

    private var beliefsSection: some View {
        ChurchSectionCard(title: "Lo Que Creemos", icon: "book.closed.fill") {
            VStack(alignment: .leading, spacing: 0) {
                BeliefRow(
                    title: "La Biblia",
                    text: "La Biblia es la autoridad final en todos los asuntos de fe y práctica. Usamos la Reina Valera 1960."
                )
                Divider().padding(.leading, 16)
                BeliefRow(
                    title: "Dios",
                    text: "Un Dios eterno manifestado en tres personas — Padre, Hijo y Espíritu Santo."
                )
                Divider().padding(.leading, 16)
                BeliefRow(
                    title: "Salvación",
                    text: "La salvación se obtiene únicamente por arrepentimiento y fe en el sacrificio sustitutorio de Jesucristo."
                )
                Divider().padding(.leading, 16)
                BeliefRow(
                    title: "La Iglesia",
                    text: "Asambleas locales de creyentes bautizados que se reúnen para adorar, confraternizar y tomar la comunión."
                )
                Divider().padding(.leading, 16)
                BeliefRow(
                    title: "Tiempos Finales",
                    text: "Creemos en el arrebatamiento pre-tribulacional, el reinado milenial de Cristo y la vida eterna."
                )
            }
        }
    }

    // MARK: - Connect

    private var connectSection: some View {
        ChurchSectionCard(title: "Conéctate", icon: "link") {
            VStack(spacing: 0) {
                ConnectRow(label: "Facebook", icon: "network", urlString: "https://facebook.com/ibblb")
                Divider().padding(.leading, 16)
                ConnectRow(label: "YouTube", icon: "play.rectangle.fill", urlString: "https://youtube.com/IBBLBvideo")
                Divider().padding(.leading, 16)
                ConnectRow(label: "Instagram", icon: "camera.fill", urlString: "https://instagram.com/ibblongbeach")
                Divider().padding(.leading, 16)
                ConnectRow(label: "Correo", icon: "envelope.fill", urlString: "mailto:info@ibblb.org")
                Divider().padding(.leading, 16)
                ConnectRow(label: "Teléfono", icon: "phone.fill", urlString: "tel:5629127107")
            }
        }
    }

    // MARK: - Actions

    private func openMaps() {
        let address = "3824+Woodruff+Ave,+Long+Beach,+CA"
        #if canImport(UIKit)
        if let url = URL(string: "maps://?address=\(address)") {
            UIApplication.shared.open(url)
        }
        #endif
    }
}

// MARK: - Subviews

private struct ChurchSectionCard<Content: View>: View {
    let title: String
    let icon: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)

            Divider()

            content()
        }
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private struct ServiceTimeRow: View {
    let day: String
    let time: String
    let label: String

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(.subheadline)
                Text(day)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(time)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.accentColor)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

private struct BeliefRow: View {
    let title: String
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.subheadline.weight(.semibold))
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ConnectRow: View {
    let label: String
    let icon: String
    let urlString: String

    var body: some View {
        Button {
            guard let url = URL(string: urlString) else { return }
            #if canImport(UIKit)
            UIApplication.shared.open(url)
            #endif
        } label: {
            HStack {
                Image(systemName: icon)
                    .font(.system(size: 15))
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 24)
                Text(label)
                    .font(.subheadline)
                    .foregroundStyle(.primary)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
    }
}

#if canImport(UIKit)
#Preview {
    ChurchView()
}
#endif
