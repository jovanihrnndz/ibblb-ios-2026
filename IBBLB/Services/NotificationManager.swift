#if canImport(Combine)
import Combine
#endif
import Foundation
import Observation

// MARK: - Notification Names

extension Notification.Name {
    static let openSermonFromNotification = Notification.Name("openSermonFromNotification")
    static let openEventFromNotification = Notification.Name("openEventFromNotification")
    static let openLivestreamFromNotification = Notification.Name("openLivestreamFromNotification")
}

// MARK: - iOS Implementation

#if canImport(UserNotifications)
import UserNotifications
#if canImport(UIKit)
import UIKit
#endif

@MainActor
@Observable
final class NotificationManager {

    static let shared = NotificationManager()

    private let tokenCacheKey = "registeredDeviceToken"
    private let optInKey = "sermonsNotificationsEnabled"

    var isOptedIn: Bool {
        didSet {
            UserDefaults.standard.set(isOptedIn, forKey: optInKey)
        }
    }

    var authorizationStatus: UNAuthorizationStatus = .notDetermined
    var preferences: NotificationPreferences = NotificationPreferences.load()

    private init() {
        self.isOptedIn = UserDefaults.standard.bool(forKey: "sermonsNotificationsEnabled")
    }

    private let networkSession: URLSession = {
        let config = URLSessionConfiguration.default
        config.urlCache = URLCache.shared
        config.requestCachePolicy = .useProtocolCachePolicy
        #if canImport(CryptoKit)
        return URLSession(configuration: config, delegate: CertificatePinningDelegate(), delegateQueue: nil)
        #else
        return URLSession(configuration: config)
        #endif
    }()

    // MARK: - Permission

    func refreshAuthorizationStatus() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        authorizationStatus = settings.authorizationStatus
    }

    func optIn() async {
        isOptedIn = true
        await requestPermission()
        await refreshAuthorizationStatus()
    }

    func optOut() {
        isOptedIn = false
    }

    /// Requests notification authorization if not yet determined, then registers with APNs.
    func requestPermission() async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()

        switch settings.authorizationStatus {
        case .notDetermined:
            do {
                let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
                if granted {
                    #if canImport(UIKit)
                    UIApplication.shared.registerForRemoteNotifications()
                    #endif
                }
            } catch {
                #if DEBUG
                print("❌ Notification authorization error: \(error.localizedDescription)")
                #endif
            }
        case .authorized, .provisional:
            #if canImport(UIKit)
            UIApplication.shared.registerForRemoteNotifications()
            #endif
        default:
            break
        }
    }

    // MARK: - Token Registration

    /// Hex-encodes the APNs device token and upserts it to Supabase `device_tokens`.
    /// Caches the token in UserDefaults to skip duplicate network calls on the same token.
    func registerDeviceToken(_ tokenData: Data) async {
        guard isOptedIn else {
            #if DEBUG
            print("ℹ️ Notifications opted out — skipping token registration")
            #endif
            return
        }

        let token = tokenData.map { byte in
            let hex = String(byte, radix: 16, uppercase: false)
            return hex.count == 1 ? "0\(hex)" : hex
        }.joined()

        let cached = UserDefaults.standard.string(forKey: tokenCacheKey)
        // Always upsert if preferences may have changed
        guard token != cached else {
            await syncPreferences()
            return
        }

        guard let url = URL(string: "\(APIConfig.supabaseURL)/rest/v1/device_tokens") else { return }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue(APIConfig.supabaseAnonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(APIConfig.supabaseAnonKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("resolution=merge-duplicates,return=minimal", forHTTPHeaderField: "Prefer")

        let body: [String: Any] = [
            "token": token,
            "platform": "ios",
            "apns_environment": APNsEnvironmentDetector.environment.rawValue,
            "sermons_enabled": preferences.sermonsEnabled,
            "events_enabled": preferences.eventsEnabled,
            "livestream_enabled": preferences.livestreamEnabled
        ]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)

        do {
            let (_, response) = try await networkSession.data(for: request)
            if let httpResponse = response as? HTTPURLResponse,
               (200...299).contains(httpResponse.statusCode) {
                UserDefaults.standard.set(token, forKey: tokenCacheKey)
                #if DEBUG
                print("✅ Device token registered with preferences")
                #endif
            }
        } catch {
            #if DEBUG
            print("❌ Device token upsert failed: \(error.localizedDescription)")
            #endif
        }
    }

    func syncPreferences() async {
        guard let token = UserDefaults.standard.string(forKey: tokenCacheKey) else { return }

        guard let url = URL(string: "\(APIConfig.supabaseURL)/rest/v1/device_tokens?token=eq.\(token)") else { return }

        var request = URLRequest(url: url)
        request.httpMethod = "PATCH"
        request.setValue(APIConfig.supabaseAnonKey, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(APIConfig.supabaseAnonKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body: [String: Any] = [
            "apns_environment": APNsEnvironmentDetector.environment.rawValue,
            "sermons_enabled": preferences.sermonsEnabled,
            "events_enabled": preferences.eventsEnabled,
            "livestream_enabled": preferences.livestreamEnabled
        ]
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)

        do {
            let (_, response) = try await networkSession.data(for: request)
            if let httpResponse = response as? HTTPURLResponse,
               (200...299).contains(httpResponse.statusCode) {
                preferences.save()
                #if DEBUG
                print("✅ Preferences synced")
                #endif
            } else {
                #if DEBUG
                let code = (response as? HTTPURLResponse)?.statusCode ?? -1
                print("⚠️ Preference sync status \(code)")
                #endif
            }
        } catch {
            #if DEBUG
            print("❌ Preference sync failed: \(error.localizedDescription)")
            #endif
        }
    }

    // MARK: - Deep Link Routing

    /// Reads `sermon_id` and `notification_type` from the notification payload and
    /// posts the appropriate `NotificationCenter` notification for the UI to handle.
    func handleNotificationTap(userInfo: [AnyHashable: Any]) {
        guard let type = userInfo["notification_type"] as? String else { return }

        switch type {
        case "new_sermon":
            guard let sermonId = userInfo["sermon_id"] as? String else { return }
            NotificationCenter.default.post(
                name: .openSermonFromNotification,
                object: nil,
                userInfo: ["sermon_id": sermonId]
            )
        case "new_event":
            guard let eventId = userInfo["event_id"] as? String else { return }
            NotificationCenter.default.post(
                name: .openEventFromNotification,
                object: nil,
                userInfo: ["event_id": eventId]
            )
        case "livestream_live":
            guard let streamId = userInfo["stream_id"] as? String else { return }
            NotificationCenter.default.post(
                name: .openLivestreamFromNotification,
                object: nil,
                userInfo: ["stream_id": streamId]
            )
        case "livestream_reminder":
            guard let streamId = userInfo["stream_id"] as? String else { return }
            NotificationCenter.default.post(
                name: .openLivestreamFromNotification,
                object: nil,
                userInfo: ["stream_id": streamId]
            )
        default:
            break
        }
    }
}

// MARK: - Android Stub

#else

/// Android stub — Firebase Cloud Messaging replaces this in a future phase.
/// Satisfies all callers at compile time; push notifications are a no-op until implemented.
@MainActor
@Observable
final class NotificationManager {

    static let shared = NotificationManager()

    var isOptedIn = false
    var authorizationStatus: Int = 0  // Replaces UNAuthorizationStatus

    private init() {}

    func refreshAuthorizationStatus() async {}
    func optIn() async { isOptedIn = true }
    func optOut() { isOptedIn = false }
    func requestPermission() async {}
    func registerDeviceToken(_ tokenData: Data) async {}
    func syncPreferences() async {}
    func handleNotificationTap(userInfo: [AnyHashable: Any]) {}
}

#endif
