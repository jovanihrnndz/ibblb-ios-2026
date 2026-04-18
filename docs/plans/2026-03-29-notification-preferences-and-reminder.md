# Notification Preferences & Livestream Reminder Implementation Plan

> **For Claude:** REQUIRED SUB-SKILL: Use superpowers:executing-plans to implement this plan task-by-task.

**Goal:** Add per-category notification toggles (sermons / events / livestream) and an automatic 30-minute pre-livestream reminder push.

**Architecture:** Preferences are stored as boolean columns on the `device_tokens` row so edge functions filter server-side. The 30-min reminder is a dedicated `check-livestream-reminders` edge function scheduled via Supabase Cron (no pg_net needed). The iOS opt-in sheet shows toggles before the system permission prompt; the same view is reachable from a settings icon in the Sermons nav bar.

**Tech Stack:** Swift 6 / SwiftUI, Supabase REST API, Deno edge functions, Supabase Cron

---

## Task 1: Database — add preference columns to device_tokens

**Files:**
- Create: `supabase/migrations/20260329000001_device_token_preferences.sql`

**Step 1: Write the migration**

```sql
alter table device_tokens
  add column if not exists sermons_enabled   boolean not null default true,
  add column if not exists events_enabled    boolean not null default true,
  add column if not exists livestream_enabled boolean not null default true;
```

**Step 2: Apply via CLI**

```bash
supabase db push
```

Expected: migration applied with no errors.

**Step 3: Commit**

```bash
git add supabase/migrations/20260329000001_device_token_preferences.sql
git commit -m "feat: add notification preference columns to device_tokens"
```

---

## Task 2: Database — add reminder_sent to livestream_events

**Files:**
- Create: `supabase/migrations/20260329000002_livestream_reminder_sent.sql`

**Step 1: Write the migration**

```sql
alter table livestream_events
  add column if not exists reminder_sent boolean not null default false;
```

**Step 2: Apply**

```bash
supabase db push
```

**Step 3: Commit**

```bash
git add supabase/migrations/20260329000002_livestream_reminder_sent.sql
git commit -m "feat: add reminder_sent column to livestream_events"
```

---

## Task 3: iOS — NotificationPreferences model

**Files:**
- Create: `IBBLB/Services/NotificationPreferences.swift`

**Step 1: Write the file**

```swift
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
```

**Step 2: Verify it compiles** — build the project (Cmd+B). No errors expected.

**Step 3: Commit**

```bash
git add IBBLB/Services/NotificationPreferences.swift
git commit -m "feat: add NotificationPreferences model with UserDefaults persistence"
```

---

## Task 4: iOS — update NotificationManager to include preferences

**Files:**
- Modify: `IBBLB/Services/NotificationManager.swift`

**Step 1: Add `preferences` property and update `registerDeviceToken`**

Replace the existing `registerDeviceToken` method with:

```swift
var preferences: NotificationPreferences = NotificationPreferences.load()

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
        "sermons_enabled": preferences.sermonsEnabled,
        "events_enabled": preferences.eventsEnabled,
        "livestream_enabled": preferences.livestreamEnabled
    ]
    request.httpBody = try? JSONSerialization.data(withJSONObject: body)

    do {
        let (_, response) = try await URLSession.shared.data(for: request)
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

/// Call when user changes a preference toggle after initial registration.
func syncPreferences() async {
    guard let token = UserDefaults.standard.string(forKey: tokenCacheKey) else { return }
    preferences.save()

    guard let url = URL(string: "\(APIConfig.supabaseURL)/rest/v1/device_tokens?token=eq.\(token)") else { return }

    var request = URLRequest(url: url)
    request.httpMethod = "PATCH"
    request.setValue(APIConfig.supabaseAnonKey, forHTTPHeaderField: "apikey")
    request.setValue("Bearer \(APIConfig.supabaseAnonKey)", forHTTPHeaderField: "Authorization")
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")

    let body: [String: Any] = [
        "sermons_enabled": preferences.sermonsEnabled,
        "events_enabled": preferences.eventsEnabled,
        "livestream_enabled": preferences.livestreamEnabled
    ]
    request.httpBody = try? JSONSerialization.data(withJSONObject: body)

    do {
        let (_, response) = try await URLSession.shared.data(for: request)
        #if DEBUG
        if let httpResponse = response as? HTTPURLResponse {
            print(httpResponse.statusCode == 204 ? "✅ Preferences synced" : "⚠️ Preference sync status \(httpResponse.statusCode)")
        }
        #endif
    } catch {
        #if DEBUG
        print("❌ Preference sync failed: \(error.localizedDescription)")
        #endif
    }
}
```

Also add `"livestream_reminder"` to `handleNotificationTap`:

```swift
case "livestream_reminder":
    guard let streamId = userInfo["stream_id"] as? String else { return }
    NotificationCenter.default.post(
        name: .openLivestreamFromNotification,
        object: nil,
        userInfo: ["stream_id": streamId]
    )
```

**Step 2: Build (Cmd+B)** — no errors expected.

**Step 3: Commit**

```bash
git add IBBLB/Services/NotificationManager.swift
git commit -m "feat: add preference columns to token upsert and syncPreferences method"
```

---

## Task 5: iOS — NotificationPreferencesView

**Files:**
- Create: `IBBLB/Features/Settings/NotificationPreferencesView.swift`

**Step 1: Write the view**

```swift
import SwiftUI

struct NotificationPreferencesView: View {
    @Binding var preferences: NotificationPreferences
    let onConfirm: () -> Void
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
                        onConfirm()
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
```

**Step 2: Build** — no errors expected.

**Step 3: Commit**

```bash
git add IBBLB/Features/Settings/NotificationPreferencesView.swift
git commit -m "feat: add NotificationPreferencesView with three category toggles"
```

---

## Task 6: iOS — first-launch preferences sheet

**Files:**
- Modify: `IBBLB/App/AppRootView.swift`

**Step 1: Add state and sheet to AppRootView**

Add state:
```swift
@State private var showNotificationPrompt = false
@State private var notifPreferences = NotificationPreferences.load()
```

Add `.sheet` after the existing `.sheet(isPresented: $showNowPlaying)`:
```swift
.sheet(isPresented: $showNotificationPrompt) {
    NavigationStack {
        NotificationPreferencesView(
            preferences: $notifPreferences,
            onConfirm: {
                notifPreferences.save()
                NotificationManager.shared.preferences = notifPreferences
                showNotificationPrompt = false
                NotificationPreferences.hasSeenPrompt = true
                Task {
                    await NotificationManager.shared.optIn()
                }
            },
            showConfirmButton: true
        )
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Ahora no") {
                    showNotificationPrompt = false
                    NotificationPreferences.hasSeenPrompt = true
                }
            }
        }
    }
    .presentationDetents([.medium])
}
```

Update the `.task` block that calls `requestPermission`:
```swift
.task {
    if NotificationManager.shared.isOptedIn {
        await NotificationManager.shared.requestPermission()
    } else if !NotificationPreferences.hasSeenPrompt {
        // Small delay so splash clears first
        try? await Task.sleep(nanoseconds: 800_000_000)
        showNotificationPrompt = true
    }
}
```

Also wire up `openLivestreamFromNotification` and `openEventFromNotification` deep links (add alongside the existing `openSermonFromNotification` receiver):
```swift
.onReceive(NotificationCenter.default.publisher(for: .openLivestreamFromNotification)) { _ in
    selectedTab = .live
}
.onReceive(NotificationCenter.default.publisher(for: .openEventFromNotification)) { _ in
    selectedTab = .events
}
```

**Step 2: Remove the duplicate `requestPermission()` call in `IBBLBApp.swift`** — it fires before the prompt now, so delete the `.task` block there.

**Step 3: Build** — no errors expected.

**Step 4: Commit**

```bash
git add IBBLB/App/AppRootView.swift IBBLB/App/IBBLBApp.swift
git commit -m "feat: show notification preferences sheet on first launch before APNs prompt"
```

---

## Task 7: iOS — settings access from Sermons nav bar

**Files:**
- Modify: `IBBLB/Features/Sermons/SermonsView.swift`

**Step 1: Read SermonsView.swift to find the NavigationStack toolbar**

Locate the `.toolbar` modifier and add:
```swift
ToolbarItem(placement: .topBarTrailing) {
    Button {
        showNotificationSettings = true
    } label: {
        Image(systemName: "bell.badge")
    }
}
```

Add state at the top of the struct:
```swift
@State private var showNotificationSettings = false
@State private var notifPreferences = NotificationPreferences.load()
```

Add sheet:
```swift
.sheet(isPresented: $showNotificationSettings, onDismiss: {
    Task { await NotificationManager.shared.syncPreferences() }
}) {
    NavigationStack {
        NotificationPreferencesView(preferences: $notifPreferences, onConfirm: {})
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Listo") { showNotificationSettings = false }
                }
            }
    }
    .presentationDetents([.medium])
}
```

**Step 2: Build** — no errors expected.

**Step 3: Commit**

```bash
git add IBBLB/Features/Sermons/SermonsView.swift
git commit -m "feat: add notification settings button to Sermons nav bar"
```

---

## Task 8: Edge functions — filter tokens by preference columns

**Files:**
- Modify: `supabase/functions/send-sermon-notification/index.ts`
- Modify: `supabase/functions/send-event-notification/index.ts`
- Modify: `supabase/functions/send-livestream-notification/index.ts`

**Step 1: In each function, add the filter to the device_tokens query**

`send-sermon-notification`:
```ts
const { data: rows, error: dbError } = await supabase
  .from("device_tokens")
  .select("token")
  .eq("platform", "ios")
  .eq("sermons_enabled", true);   // ADD THIS LINE
```

`send-event-notification`:
```ts
  .eq("events_enabled", true);    // ADD THIS LINE
```

`send-livestream-notification`:
```ts
  .eq("livestream_enabled", true); // ADD THIS LINE
```

**Step 2: Deploy all three**

```bash
supabase functions deploy send-sermon-notification
supabase functions deploy send-event-notification
supabase functions deploy send-livestream-notification
```

**Step 3: Commit**

```bash
git add supabase/functions/
git commit -m "feat: filter device tokens by notification preference columns in all three edge functions"
```

---

## Task 9: Edge function — check-livestream-reminders

**Files:**
- Create: `supabase/functions/check-livestream-reminders/index.ts`

**Step 1: Write the function**

```ts
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

// Reuse the APNs helpers from send-livestream-notification
// (copy the base64UrlToBytes, bytesToBase64Url, pemToDer, generateApnsJwt,
//  sendApnsNotification functions verbatim — same signatures)

interface LivestreamRow {
  id: string;
  title: string;
}

interface DeviceToken {
  token: string;
}

interface ApnsResult {
  token: string;
  status: number;
  reason?: string;
}

// [paste APNs helper functions here — identical to send-livestream-notification]

Deno.serve(async (_req: Request): Promise<Response> => {
  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL");
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    const apnsKey = Deno.env.get("APNS_KEY");
    const apnsKeyId = Deno.env.get("APNS_KEY_ID");
    const apnsTeamId = Deno.env.get("APNS_TEAM_ID");
    const apnsBundleId = Deno.env.get("APNS_BUNDLE_ID");

    if (!supabaseUrl || !serviceRoleKey || !apnsKey || !apnsKeyId || !apnsTeamId || !apnsBundleId) {
      return new Response(JSON.stringify({ error: "Missing env vars" }), { status: 500 });
    }

    const supabase = createClient(supabaseUrl, serviceRoleKey);

    // Find streams starting in 25–35 minutes that haven't had a reminder sent
    const { data: streams, error } = await supabase
      .from("livestream_events")
      .select("id, title")
      .eq("reminder_sent", false)
      .gte("starts_at", new Date(Date.now() + 25 * 60 * 1000).toISOString())
      .lte("starts_at", new Date(Date.now() + 35 * 60 * 1000).toISOString());

    if (error) {
      console.error("DB error:", error.message);
      return new Response(JSON.stringify({ error: error.message }), { status: 500 });
    }

    if (!streams || streams.length === 0) {
      return new Response(JSON.stringify({ checked: true, reminders: 0 }), { status: 200 });
    }

    // Fetch opted-in device tokens
    const { data: tokenRows } = await supabase
      .from("device_tokens")
      .select("token")
      .eq("platform", "ios")
      .eq("livestream_enabled", true);

    const tokens = (tokenRows ?? []) as DeviceToken[];

    if (tokens.length === 0) {
      return new Response(JSON.stringify({ checked: true, reminders: 0 }), { status: 200 });
    }

    const jwt = await generateApnsJwt(apnsKey, apnsKeyId, apnsTeamId);
    let totalSent = 0;

    for (const stream of streams as LivestreamRow[]) {
      const results = await Promise.all(
        tokens.map((row) =>
          sendApnsNotification(
            row.token,
            jwt,
            apnsBundleId,
            "Recordatorio de Transmisión",
            `${stream.title} — comienza en 30 minutos`,
            stream.id
          )
        )
      );

      const sent = results.filter((r) => r.status === 200).length;
      totalSent += sent;
      console.log(`Reminder sent for "${stream.title}": ${sent}/${tokens.length}`);

      // Mark reminder as sent
      await supabase
        .from("livestream_events")
        .update({ reminder_sent: true })
        .eq("id", stream.id);

      // Clean stale tokens
      const stale = results
        .filter((r) => r.status === 410 || r.reason === "BadDeviceToken")
        .map((r) => r.token);
      if (stale.length > 0) {
        await supabase.from("device_tokens").delete().in("token", stale);
      }
    }

    return new Response(
      JSON.stringify({ checked: true, reminders: streams.length, sent: totalSent }),
      { status: 200 }
    );
  } catch (err) {
    const message = err instanceof Error ? err.message : String(err);
    console.error("Unhandled error:", message);
    return new Response(JSON.stringify({ error: message }), { status: 500 });
  }
});
```

Note: the `sendApnsNotification` helper in this function should use `notification_type: "livestream_reminder"` and `stream_id` in the payload (not `notification_type: "livestream_live"`).

**Step 2: Deploy**

```bash
supabase functions deploy check-livestream-reminders
```

**Step 3: Schedule via Supabase dashboard**
- Go to Supabase dashboard → Edge Functions → check-livestream-reminders → Schedule
- Set cron: `*/5 * * * *` (every 5 minutes)

**Step 4: Commit**

```bash
git add supabase/functions/check-livestream-reminders/
git commit -m "feat: add check-livestream-reminders edge function with 30-min window"
```

---

## Task 10: Reset reminder_sent when stream is rescheduled (admin app)

**Files:**
- Modify: `ibblbadmin/ibblbadmin/Services/API/LivestreamService.swift`

**Step 1: In the `update` method, if `startsAt` is changing, reset `reminder_sent`**

Add to `LivestreamEventUpdate` struct in `ibblbadmin/ibblbadmin/Models/LivestreamEvent.swift`:
```swift
var reminderSent: Bool?

// CodingKeys: add
case reminderSent = "reminder_sent"
```

In `LivestreamService.update`, when caller passes a new `startsAt`, automatically include `reminderSent: false` in the update so the reminder fires again after rescheduling. Document this in a comment — callers don't need to set it manually.

Actually, simplest approach: add a dedicated `reschedule(id:startsAt:)` method:
```swift
func reschedule(id: String, startsAt: Date) async throws -> LivestreamEvent {
    let updates = LivestreamEventUpdate(startsAt: startsAt, reminderSent: false)
    return try await update(id: id, updates)
}
```

**Step 2: Build** — no errors.

**Step 3: Commit**

```bash
git add ibblbadmin/ibblbadmin/Services/API/LivestreamService.swift \
        ibblbadmin/ibblbadmin/Models/LivestreamEvent.swift
git commit -m "feat: reset reminder_sent when livestream is rescheduled"
```
