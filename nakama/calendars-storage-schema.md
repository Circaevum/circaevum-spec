# Calendars & Sharing – Storage Schema and RPC Contract

This document extends the [Nakama Storage Schema](./storage-schema.md) for **shared calendars** and **subscriptions**. It is used by **yin-portal** (account/calendar management) and the GL viewer to list and render calendar layers.

## Collections

### `calendars`

Calendar metadata, owned by the calendar owner.

| Field | Description |
|-------|-------------|
| **Key** | `calendar:{calendarId}` — `calendarId` is a UUID. |
| **User ID** | Owner of the calendar. |
| **Permission Read** | 2 (public) if `visibility` is `public`; 1 (owner) otherwise. RPCs enforce friends/group. |
| **Permission Write** | 1 (owner only). |

**Value (JSON):**

```json
{
  "id": "uuid",
  "ownerUserId": "nakama-user-id",
  "name": "Team Calendar",
  "color": "#00C8FF",
  "source": "native|google|microsoft|apple",
  "visibility": "private|friends|public|group:<groupId>",
  "writeMode": "owner|members",
  "createdAt": 1731282000,
  "updatedAt": 1731282000
}
```

### `calendar_events`

Events belonging to a calendar. Stored under the **calendar owner’s** user ID.

| Field | Description |
|-------|-------------|
| **Key** | `calendar:{calendarId}:event:{eventId}` |
| **User ID** | Calendar owner. |
| **Permissions** | Read/Write: 1 (owner). Subscribers read via RPC that checks subscription. |

**Value (JSON):** Same shape as existing `events` (VEVENT-style) plus optional `sourceEventId` and `metadata`:

```json
{
  "id": "event-uuid",
  "calendarId": "calendar-uuid",
  "summary": "Standup",
  "description": "",
  "dtstart": "2025-03-12T09:00:00Z",
  "dtend": "2025-03-12T09:15:00Z",
  "location": "",
  "status": "CONFIRMED",
  "color": "#9fe1e7",
  "layerId": "ownerId:calendarId",
  "sourceEventId": "google:event-id-123",
  "metadata": {},
  "created": "2025-01-01T00:00:00Z",
  "lastModified": "2025-01-10T00:00:00Z"
}
```

### `calendar_subscriptions`

Per-subscriber list of subscribed calendars. **User ID** = subscriber.

| Field | Description |
|-------|-------------|
| **Key** | `sub:{ownerUserId}:{calendarId}` |
| **User ID** | Subscriber. |
| **Permissions** | Read/Write: 1 (owner). |

**Value (JSON):**

```json
{
  "calendarId": "calendar-uuid",
  "ownerUserId": "owner-user-id",
  "displayName": "Alice – Work",
  "color": "#00C8FF",
  "canWrite": false,
  "createdAt": 1731282000
}
```

### `calendar_invites` (optional)

Inbox for share invites. **User ID** = invitee.

| Field | Description |
|-------|-------------|
| **Key** | `invite:{ownerUserId}:{calendarId}` |
| **User ID** | Invitee. |
| **Permissions** | Read/Write: 1 (owner). |

**Value (JSON):**

```json
{
  "calendarId": "calendar-uuid",
  "ownerUserId": "owner-user-id",
  "ownerUsername": "alice",
  "message": "Alice shared 'Studio Schedule' with you",
  "canWrite": false,
  "createdAt": 1731282000,
  "viewLink": "https://circaevum.com/?viewer=1&calendar=ownerId:calendarId",
  "appLink": "https://app.circaevum.com/calendar/ownerId/calendarId"
}
```

- **viewLink** — Vanilla Circaevum view (read-only) of the calendar; use when the calendar is public so the invitee can open without logging in (or with minimal auth).
- **appLink** — Yin-portal app URL for the same calendar; use when access is restricted so the invitee opens the app and (after login) sees the shared calendar.

### `share_bundles`

Groups several **owned** calendars into one **public** viewer link. Each member calendar is stored as usual under `calendars` / `calendar_events`; the bundle record only lists IDs and metadata.

| Field | Description |
|-------|-------------|
| **Key** | `bundle:{bundleId}` — `bundleId` is a UUID. |
| **User ID** | Owner of the bundle (same as calendar owner). |
| **Permission Read** | 2 (public read) so guest sessions can load bundle metadata via `rpc_get_public_bundle`. |
| **Permission Write** | 1 (owner). |

**Value (JSON):**

```json
{
  "id": "bundle-uuid",
  "ownerUserId": "nakama-user-id",
  "name": "XR conferences 2026",
  "calendarIds": ["calendar-uuid-1", "calendar-uuid-2"],
  "visibility": "public",
  "slug": "optional-shortlink",
  "createdAt": 1731282000,
  "updatedAt": 1731282000
}
```

**`slug_registry`** entries may point to either a single calendar (`calendarId`, `ownerId`) or a bundle (`bundleId`, `ownerId`, `kind`: `"bundle"`). Slugs must be unique across both kinds.

---

## RPCs

Most RPCs require an authenticated session. **`rpc_get_public_calendar`** and **`rpc_get_public_bundle`** may be called with a guest (device) session so public links work without login. Payloads and responses are JSON strings.

### `rpc_write_calendar`

Create or update a calendar. Owner only.

**Request (JSON):**

```json
{
  "calendarId": "optional-uuid-for-update",
  "name": "My Calendar",
  "color": "#00C8FF",
  "visibility": "private|friends|public|group:<groupId>",
  "writeMode": "owner|members",
  "source": "native|google|microsoft|apple"
}
```

**Response:** Full calendar object (including `id`, `ownerUserId`, `createdAt`, `updatedAt`).

---

### `rpc_list_calendars`

List calendars the current user can see: own, subscribed, and (optionally) discoverable (friends’ public/friends visibility).

**Request (JSON):** `{}` or `{ "includeDiscoverable": true }`

**Response (JSON):**

```json
{
  "own": [ { "id", "name", "color", "visibility", "source", ... } ],
  "subscribed": [ { "calendarId", "ownerUserId", "displayName", "color", "canWrite", ... } ],
  "discoverable": [ { "id", "ownerUserId", "ownerUsername", "name", "color", "visibility" } ]
}
```

---

### `rpc_delete_calendar`

Delete a calendar **owned by the caller**. Removes the `calendars` record, all `calendar_events` keys for that calendar, and the **slug registry** entry when the calendar had a public shortlink. Does **not** delete objects in the generic `events` collection — the client (yin-portal) removes those when deleting a layer.

**Request (JSON):** one of:

- `{ "calendarId": "uuid" }`
- `{ "name": "Layer name" }` — resolved case-insensitively against the owner’s calendars (same string as share/import layer name).

**Response (JSON):** `{ "ok": true, "deleted": true, "calendarId": "..." }` on success; `{ "ok": true, "deleted": false, "reason": "..." }` if there was no matching calendar (client may still delete `events`).

**Errors:** `unauthorized`, `forbidden`, `calendarId or name required`, `failed to list calendars`.

---

### `rpc_subscribe_calendar`

Subscribe the current user to a calendar. Checks visibility (friends/public/group) server-side.

**Request (JSON):**

```json
{
  "ownerUserId": "nakama-user-id",
  "calendarId": "calendar-uuid",
  "displayName": "Optional display name",
  "color": "#00C8FF"
}
```

**Response:** Subscription object.

---

### `rpc_unsubscribe_calendar`

Remove subscription.

**Request (JSON):**

```json
{
  "ownerUserId": "nakama-user-id",
  "calendarId": "calendar-uuid"
}
```

**Response:** `{ "ok": true }`

---

### `rpc_list_subscribed_events`

Return events for all calendars the user is subscribed to (for GL layers). Each calendar’s events are listed under the calendar owner; events are read from `calendar_events` with permission checks.

**Request (JSON):** `{}` or `{ "limitPerCalendar": 200 }`

**Response (JSON):**

```json
{
  "calendars": [
    {
      "calendarId": "uuid",
      "ownerUserId": "uuid",
      "displayName": "Work",
      "color": "#00C8FF",
      "events": [ { "id", "summary", "dtstart", "dtend", "color", ... } ]
    }
  ]
}
```

---

### `rpc_calendar_invite`

Send a share invite to another user (by user ID or username). Writes into `calendar_invites` for the invitee. Include **viewLink** (vanilla Circaevum view) and **appLink** (yin-portal app) so the invitee can open the calendar; client should set viewLink when the calendar is public, appLink when restricted (or both).

**Request (JSON):**

```json
{
  "userId": "invitee-user-id",
  "username": "invitee-username",
  "calendarId": "calendar-uuid",
  "message": "Optional message",
  "canWrite": false,
  "viewLink": "https://circaevum.com/?viewer=1&calendar=ownerId:calendarId",
  "appLink": "https://app.circaevum.com/calendar/ownerId/calendarId"
}
```

- Provide **userId** or **username** (server resolves username to userId if needed).
- **viewLink** / **appLink** — optional; stored in the invite so the invitee can open the calendar.

**Response:** `{ "ok": true }` or error.

---

### `rpc_accept_calendar_invite`

Accept an invite: create subscription and optionally delete the invite.

**Request (JSON):**

```json
{
  "ownerUserId": "owner-user-id",
  "calendarId": "calendar-uuid",
  "displayName": "Optional",
  "color": "#00C8FF"
}
```

**Response:** Subscription object.

---

### `rpc_list_calendar_invites`

List pending calendar invites for the current user (invitee). Returns invite objects including **viewLink** and **appLink** so the client can show “Open in Circaevum” / “Open in app”.

**Request (JSON):** `{}`

**Response (JSON):**

```json
{
  "invites": [
    {
      "calendarId": "uuid",
      "ownerUserId": "uuid",
      "ownerUsername": "alice",
      "message": "Alice shared 'Work' with you",
      "canWrite": false,
      "createdAt": 1731282000,
      "viewLink": "https://...",
      "appLink": "https://..."
    }
  ]
}
```

---

### `rpc_get_public_calendar`

Return a calendar and its events for **public** viewing. Callable with any session (e.g. guest/device session); used when someone opens a **public link** without logging in. Only succeeds if the calendar’s `visibility` is `"public"`.

**Request (JSON):**

```json
{
  "calendarId": "calendar-uuid",
  "ownerId": "owner-user-id",
  "limit": 500
}
```

**Response (JSON):**

```json
{
  "calendar": { "id", "ownerUserId", "name", "visibility", "color", ... },
  "events": [ { "id", "summary", "start", "end", "color", ... } ]
}
```

---

### `rpc_write_share_bundle`

Create a **new** public bundle of calendars owned by the caller. Sets each listed calendar’s `visibility` to `"public"` so events are readable by `rpc_get_public_bundle`. Optional **slug** registers a shortlink (same global `slug_registry` as calendars; must not collide).

**Request (JSON):**

```json
{
  "name": "XR conferences 2026",
  "calendarIds": ["uuid-1", "uuid-2"],
  "slug": "optional-shortlink"
}
```

**Response:** Full bundle object (including `id`, `calendarIds`, `slug`, timestamps).

**Errors:** `unauthorized`, `calendarIds must be a non-empty array`, `too many calendars`, `slug already in use`, `calendar not found`, `forbidden`.

---

### `rpc_get_public_bundle`

Return bundle metadata and **per-calendar layers** (name, color, events) for public viewing. Guest session OK. Skips non-public member calendars.

**Request (JSON):**

```json
{
  "bundleId": "bundle-uuid",
  "ownerId": "owner-user-id",
  "limit": 400
}
```

**Response (JSON):**

```json
{
  "bundle": { "id", "name", "ownerUserId" },
  "layers": [
    { "calendarId": "uuid", "name": "MIT XR Hackathon", "color": "#00C8FF", "events": [ ... ] }
  ]
}
```

---

### `rpc_resolve_calendar_slug`

Resolve a shortlink slug (no auth). Returns either a **calendar** or a **bundle** target.

**Request (JSON):** `{ "slug": "mit-hack-26" }`

**Response (JSON):** one of:

```json
{ "kind": "calendar", "calendarId": "uuid", "ownerId": "uuid" }
```

```json
{ "kind": "bundle", "bundleId": "uuid", "ownerId": "uuid" }
```

---

## Public link (no login)

To make a layer viewable by anyone with a link:

1. In yin-portal, use **Share calendar** → choose the layer → **Get public link**. This gets or creates a calendar for that layer, sets its `visibility` to `public`, and shows a URL like `https://your-app/?view=public&calendar=CAL_ID&owner=OWNER_ID`.
2. Anyone opening that URL (no login) sees the app; the client uses a guest (device) session and calls `rpc_get_public_calendar`. The returned events are sent to the Circaevum viewer.
3. **Multi-layer bundle:** In the same modal, choose **Multi-layer bundle**, select several layers, optional bundle title and shortlink, then **Get public link**. That calls `rpc_write_share_bundle` and opens a URL like `https://your-app/?view=public&bundle=BUNDLE_ID&owner=OWNER_ID`. The viewer loads `rpc_get_public_bundle` and shows a **layer toggle** bar so guests can show/hide each calendar layer.
4. Ensure the app is served with SPA fallback for `/view` and short paths, and deploy the calendars module so `rpc_get_public_calendar`, `rpc_get_public_bundle`, and `rpc_resolve_calendar_slug` are available.

---

## Testing

1. **Deploy the Lua module**  
   Copy `yang/spec/nakama/modules/calendars.lua` into your Nakama server’s `data/modules/` and restart. See `yang/spec/nakama/modules/README.md`.

2. **Call RPCs with a session**  
   From any client that has a valid Nakama session (e.g. yin-portal after login, or a small test page that uses `@heroiclabs/nakama-js`):
   - `client.rpc(session, 'rpc_write_calendar', JSON.stringify({ name: 'Test', visibility: 'friends' }))` → create a calendar.
   - `client.rpc(session, 'rpc_list_calendars', '{}')` → list own/subscribed.
   - `client.rpc(session, 'rpc_calendar_invite', JSON.stringify({ userId: '<friend_user_id>', calendarId: '<id>', viewLink: 'https://circaevum.com/...', appLink: 'https://app.circaevum.com/...' }))` → send invite.
   - From the invitee account: `client.rpc(session, 'rpc_list_calendar_invites', '{}')` → see pending invites; `client.rpc(session, 'rpc_accept_calendar_invite', JSON.stringify({ ownerUserId, calendarId }))` → accept.

3. **Share from yin-portal**  
   Log in → Account → **Share calendar**. In the modal, pick a friend from the list or type another user’s username. Optionally add a message, then **Send invite**. The invite includes the calendar and two links: **viewLink** (vanilla Circaevum view; use when the calendar is public) and **appLink** (yin-portal app; use when restricted). The invitee can list pending invites via `rpc_list_calendar_invites`, open either link, and accept via `rpc_accept_calendar_invite`.

---

## Client usage (yin-portal)

- Use **NakamaCircaevum** (or the Nakama client used by yin-portal) with the session after login.
- Call `client.rpc(session, 'rpc_list_calendars', body)` etc. with JSON string payloads.
- Map `rpc_list_subscribed_events` → GL layers: one layer per calendar with `layerId = ownerUserId + ':' + calendarId`, feed events into the existing event pipeline.

## Server module

The Lua implementation lives in **yang/spec/nakama/modules/calendars.lua**. Copy it into your Nakama server’s **data/modules/** directory; it auto-registers on load. See **yang/spec/nakama/modules/README.md** for deploy steps and [Nakama Lua Runtime](https://heroiclabs.com/docs/nakama/server-framework/lua-runtime/) for API details.
