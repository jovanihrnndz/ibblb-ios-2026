# Notification Preferences & Livestream Reminder

## D1 — Per-Category Notification Preferences

### Goal
Users pick which push notifications they receive (sermons, events, livestream). Preferences live server-side so edge functions only push to opted-in devices.

### Schema
Add to `device_tokens`:
```sql
sermons_enabled    boolean default true
events_enabled     boolean default true
livestream_enabled boolean default true
```

### iOS Flow
1. First opt-in: show 3 toggles before APNs permission request
2. `NotificationManager.registerDeviceToken` upserts token with current preference values
3. Settings → Notifications section: changing a toggle immediately PATCHes the device token row

### Edge Function Changes
Each function adds one filter when fetching tokens:
- `send-sermon-notification` → `.eq("sermons_enabled", true)`
- `send-event-notification` → `.eq("events_enabled", true)`
- `send-livestream-notification` → `.eq("livestream_enabled", true)`

---

## D2 — 30-Minute Livestream Reminder

### Goal
Auto-send a push 30 minutes before any scheduled livestream. No admin action required beyond setting `starts_at`.

### Schema
Add to `livestream_events`:
```sql
reminder_sent boolean default false
```

### Mechanism
- pg_cron job runs every 5 minutes
- Finds streams where `starts_at` between `now + 25min` and `now + 35min` AND `reminder_sent = false`
- Calls `send-livestream-reminder` edge function via `pg_net.http_post`
- Marks `reminder_sent = true` to prevent duplicate sends

### New Edge Function: `send-livestream-reminder`
- Title: `"Recordatorio de Transmisión"`
- Body: `"{title} — comienza en 30 minutos"`
- `notification_type: "livestream_reminder"` (deep links to Livestream screen)
- Filters device tokens by `livestream_enabled = true`
