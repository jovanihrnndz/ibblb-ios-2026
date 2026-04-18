//
//  GivingView.swift
//  IBBLB
//
//  Giving page view matching the design specification
//

import SwiftUI
import Observation

struct GivingView: View {
    @State private var viewModel = GivingViewModel()
    @State private var notificationManager = NotificationManager.shared
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                BannerView()
                    .frame(maxWidth: .infinity)
                
                ZStack {
                    Color(.systemBackground)
                        .ignoresSafeArea()
                    
                    ScrollView {
                        VStack(spacing: 24) {
                            // Subtitle
                            Text("Trust God with your finances by giving your first 10% back to Him.")
                                .font(.system(size: 16))
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 32)
                            
                            // Total Given Box
                            VStack(spacing: 8) {
                                Text("$\(Int(viewModel.totalGiven))")
                                    .font(.system(size: 48, weight: .bold))
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 32)
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(Color(.systemGray6))
                            )
                            .padding(.horizontal, 32)
                            
                            // Give Button
                            Button(action: {
                                viewModel.openGivingURL()
                            }) {
                                HStack(spacing: 12) {
                                    Image(systemName: "creditcard.fill")
                                        .font(.system(size: 18, weight: .semibold))
                                    
                                    Text("Give with Sharefaith Giving")
                                        .font(.system(size: 17, weight: .bold))
                                }
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 16)
                                .background(
                                    RoundedRectangle(cornerRadius: 12)
                                        .fill(Color(red: 0.0, green: 0.48, blue: 1.0)) // iOS blue
                                )
                            }
                            .padding(.horizontal, 32)
                            
                            // Manage Account Link
                            Button(action: {
                                viewModel.openManageAccount()
                            }) {
                                Text("Manage Your Account & Scheduled Gifts.")
                                    .font(.system(size: 14))
                                    .foregroundStyle(.secondary)
                            }
                            
                            Spacer().frame(height: 20)
                            notificationsSection
                            Spacer().frame(height: 20)
                        }
                        .padding(.top, 8)
                    }
                    #if !os(macOS)
                    .toolbar(.hidden, for: .navigationBar)
                    #endif
                    .task {
                        await viewModel.loadGivingPage()
                    }
                    .task {
                        await notificationManager.refreshAuthorizationStatus()
                    }
                }
            }
            .ignoresSafeArea(edges: .top)
        }
    }

    private var notificationsSection: some View {
        @Bindable var notificationManager = notificationManager

        return VStack(alignment: .leading, spacing: 16) {
            Text("Notifications")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(.primary)

            VStack(spacing: 0) {
                #if canImport(UIKit)
                    if notificationManager.authorizationStatus == .denied {
                        HStack {
                            notificationDescription
                            Spacer()
                            Button("Open Settings") {
                                if let url = URL(string: UIApplication.openSettingsURLString) {
                                    UIApplication.shared.open(url)
                                }
                            }
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(.blue)
                        }
                    } else {
                        Toggle(isOn: $notificationManager.preferences.sermonsEnabled) {
                            notificationDescription
                        }
                        .onChange(of: notificationManager.preferences.sermonsEnabled) { _, isOn in
                            Task {
                                if isOn {
                                    await notificationManager.optIn()
                                }
                                notificationManager.preferences.save()
                                await notificationManager.syncPreferences()
                            }
                        }
                    }
                #else
                    Toggle(isOn: $notificationManager.preferences.sermonsEnabled) {
                        notificationDescription
                    }
                    .onChange(of: notificationManager.preferences.sermonsEnabled) { _, isOn in
                        Task {
                            if isOn {
                                await notificationManager.optIn()
                            }
                            notificationManager.preferences.save()
                            await notificationManager.syncPreferences()
                        }
                    }
                #endif
            }
            .padding(16)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color(.systemGray6))
            )
        }
        .padding(.horizontal, 32)
    }

    private var notificationDescription: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("New Sermons")
                .font(.system(size: 16))
                .foregroundStyle(.primary)
            Text("Get notified when a new sermon is posted.")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
        }
    }
}

#if canImport(UIKit)
#Preview {
    GivingView()
}
#endif
