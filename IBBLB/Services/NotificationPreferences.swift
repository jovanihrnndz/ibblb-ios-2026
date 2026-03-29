import Foundation

struct NotificationPreferences: Equatable {
    var sermonsEnabled: Bool
    var eventsEnabled: Bool
    var livestreamEnabled: Bool

    static let `default` = NotificationPreferences(
        sermonsEnabled: true,
        eventsEnabled: true,
        livestreamEnabled: true
    )

    private enum Keys {
        static let sermons    = "notif_sermons_enabled"
        static let events     = "notif_events_enabled"
        static let livestream = "notif_livestream_enabled"
        static let hasSeen    = "notif_prefs_seen"
    }

    static func load() -> NotificationPreferences {
        let defaults = UserDefaults.standard
        return NotificationPreferences(
            sermonsEnabled:    defaults.object(forKey: Keys.sermons)    as? Bool ?? true,
            eventsEnabled:     defaults.object(forKey: Keys.events)     as? Bool ?? true,
            livestreamEnabled: defaults.object(forKey: Keys.livestream) as? Bool ?? true
        )
    }

    func save() {
        let defaults = UserDefaults.standard
        defaults.set(sermonsEnabled,    forKey: Keys.sermons)
        defaults.set(eventsEnabled,     forKey: Keys.events)
        defaults.set(livestreamEnabled, forKey: Keys.livestream)
    }

    static var hasSeenPrompt: Bool {
        get { UserDefaults.standard.bool(forKey: Keys.hasSeen) }
        set { UserDefaults.standard.set(newValue, forKey: Keys.hasSeen) }
    }
}
