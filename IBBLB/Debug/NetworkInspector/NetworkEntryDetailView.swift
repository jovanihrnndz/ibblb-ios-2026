#if DEBUG && canImport(UIKit)
import SwiftUI

struct NetworkEntryDetailView: View {
    let entry: NetworkEntry
    @State private var tab: Tab = .response

    enum Tab: String, CaseIterable {
        case response = "Response"
        case request = "Request"
        case headers = "Headers"
    }

    var body: some View {
        VStack(spacing: 0) {
            summaryBar
            tabPicker
            ScrollView {
                switch tab {
                case .response: bodyText(entry.prettyResponseBody, placeholder: "No response body")
                case .request:  bodyText(entry.prettyRequestBody,  placeholder: "No request body")
                case .headers:  headersView
                }
            }
        }
        .navigationTitle(entry.path)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var summaryBar: some View {
        HStack(spacing: 12) {
            Text(entry.method)
                .font(.caption.bold()).foregroundStyle(.white)
                .padding(.horizontal, 6).padding(.vertical, 3)
                .background(Color.accentColor).clipShape(RoundedRectangle(cornerRadius: 4))
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.host).font(.caption).foregroundStyle(.secondary)
                Text(entry.path).font(.caption2).foregroundStyle(.tertiary).lineLimit(1)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                if let code = entry.statusCode {
                    Text("\(code)")
                        .font(.caption.bold()).foregroundStyle(.white)
                        .padding(.horizontal, 6).padding(.vertical, 3)
                        .background(statusColor(code)).clipShape(RoundedRectangle(cornerRadius: 4))
                }
                Text(entry.formattedDuration).font(.caption2).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(Color(.secondarySystemBackground))
    }

    private var tabPicker: some View {
        Picker("Tab", selection: $tab) {
            ForEach(Tab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.segmented)
        .padding(.horizontal, 16).padding(.vertical, 8)
    }

    private func bodyText(_ text: String, placeholder: String) -> some View {
        Group {
            if text.isEmpty {
                Text(placeholder).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(16)
            } else {
                Text(text)
                    .font(.system(.caption, design: .monospaced))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16).textSelection(.enabled)
            }
        }
    }

    private var headersView: some View {
        VStack(alignment: .leading, spacing: 0) {
            headerSection("Response Headers", headers: entry.responseHeaders)
            headerSection("Request Headers",  headers: entry.requestHeaders)
        }
        .padding(16)
    }

    private func headerSection(_ title: String, headers: [String: String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption.uppercaseSmallCaps()).foregroundStyle(.secondary).padding(.top, 12)
            ForEach(headers.sorted(by: { $0.key < $1.key }), id: \.key) { key, value in
                HStack(alignment: .top) {
                    Text(key).font(.caption.bold()).frame(width: 140, alignment: .leading)
                    Text(value).font(.caption).foregroundStyle(.secondary).textSelection(.enabled)
                }
            }
        }
    }

    private func statusColor(_ code: Int) -> Color {
        switch code {
        case 200...299: return .green
        case 300...399: return .blue
        case 400...499: return .orange
        default:        return .red
        }
    }
}
#endif
