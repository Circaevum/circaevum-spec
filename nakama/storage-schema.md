# Nakama Storage Schema

## Overview

Circaevum stores event data and user configuration in Nakama storage. This document defines the storage schema used by both Web and Unity implementations.

**See also:** [Calendars & Sharing](./calendars-storage-schema.md) — shared calendars, subscriptions, invites, and RPCs for yin-portal and GL layers.

## Connection Details

**From Unity NakamaClient.cs:**
- Scheme: `http`
- Host: `142.93.251.136`
- Port: `7350`
- Server Key: `defaultkey`

**Environment Variables:**
- `NAKAMA_HOST` - Server hostname
- `NAKAMA_PORT` - Server port
- `NAKAMA_SERVER_KEY` - Server key

## Collections

### `events`

Stores VEVENT (RFC 5545) formatted events.

**Key Format:**
- `vevent_{uid_hash}` - Hashed UID for long IDs
- `{uid}` - Direct UID if short enough (≤128 bytes)

**Value Format:**
```json
{
  "uid": "unique-event-id@example.com",
  "dtstart": "2024-01-15T10:00:00Z",
  "dtend": "2024-01-15T11:00:00Z",
  "summary": "Event Title",
  "description": "Event description",
  "location": "Event location",
  "status": "CONFIRMED",
  "created": "2024-01-01T00:00:00Z",
  "lastModified": "2024-01-10T00:00:00Z",
  "color": "#9fe1e7",
  "layerId": "calendar-1"
}
```

**Permissions:**
- Read: Owner (1)
- Write: Owner (1)

### `tokens`

Stores OAuth tokens for third-party integrations.

**Key Format:**
- `{provider}_{user_id}_{token_type}` - e.g., `google_user123_access`
- `{provider}_{uuid}` - Alternative format

**Value Format:**
```json
{
  "provider": "google",
  "accessToken": "ya29.a0AfH6...",
  "refreshToken": "1//0g...",
  "expiresAt": "2024-01-16T10:00:00Z",
  "scope": "https://www.googleapis.com/auth/calendar",
  "userId": "user123"
}
```

**Permissions:**
- Read: Owner (1)
- Write: Owner (1)

### `user_data`

Stores user profile and configuration.

**Key Format:**
- `profile` - User profile
- `settings` - User settings
- `layers` - Layer configurations

**Value Format (profile):**
```json
{
  "userId": "user123",
  "username": "user@example.com",
  "tier": "architect",
  "connectedServices": ["google", "microsoft"],
  "createdAt": "2024-01-01T00:00:00Z"
}
```

**Value Format (settings):**
```json
{
  "defaultZoomLevel": 2,
  "lightMode": false,
  "viewMode": 0,
  "showTimeMarkers": true
}
```

**Value Format (layers):**
```json
{
  "layers": [
    {
      "id": "calendar-1",
      "name": "My Calendar",
      "color": "#9fe1e7",
      "visible": true,
      "opacity": 1.0
    }
  ]
}
```

**Yin-portal** uses the same `layers` collection with **per-key** objects (not the array above):

| Key | Purpose |
|-----|---------|
| `list` | `{ "layerNames": string[] }` — extra empty layer names |
| `enabled` | `{ "enabled": { [layerName]: boolean } }` — viewer visibility |
| `calendars` | `{ "groups": [{ "id", "name", "layerNames": string[] }] }` — UI calendar panels; each group lists which layer names sit in that panel (drag-and-drop order). Synced when layout changes. |

**Permissions:**
- Read: Owner (1)
- Write: Owner (1)

### `devices`

Stores device linkage information (Unity-specific).

**Key Format:**
- `{device_id}` - Device unique identifier

**Value Format:**
```json
{
  "deviceId": "device123",
  "userId": "user123",
  "linkedAt": "2024-01-01T00:00:00Z"
}
```

**Permissions:**
- Read: Owner (1)
- Write: Owner (1)

### `zhong_session_analytics` (Zhong)

Stores per-project session analytics (prompts, token counts) so the public Zhong dashboard can show them when local session data is missing.

**Key format:** `{projectCode}` — e.g. `26Q1W01`

**Value format:**
```json
{
  "projectCode": "26Q1W01",
  "totalTokens": 15000,
  "totalPrompts": 42,
  "sessionCount": 3,
  "lastUpdated": "2026-02-11T12:00:00.000Z",
  "sessions": [
    { "id": "...", "totalTokens": 5000, "startTime": "...", "endTime": "...", "description": "..." }
  ]
}
```

**Permissions:** Owner read (1), Owner write (1). Pushed when running Zhong locally after syncing from `~/.cursor/sessions.json`; loaded in SessionStats when opening public Zhong with no local data.

### `users`

Stores user account linkage (Unity-specific).

**Key Format:**
- `{user_id}` - User identifier

**Value Format:**
```json
{
  "userId": "user123",
  "userName": "user@example.com",
  "deviceIds": ["device123"],
  "createdAt": "2024-01-01T00:00:00Z"
}
```

**Permissions:**
- Read: Owner (1)
- Write: Owner (1)

## Storage Operations

### Read Events

**Unity:**
```csharp
var result = await client.ListUsersStorageObjectsAsync(
    session, 
    "events", 
    session.UserId, 
    100
);
```

**Web:**
```javascript
const result = await client.readStorageObjects(session, {
  collection: 'events'
});
```

### Write Events

**Unity:**
```csharp
var writeObj = new WriteStorageObject {
    Collection = "events",
    Key = BuildStorageKey(event.Uid),
    Value = JsonConvert.SerializeObject(event)
};
await client.WriteStorageObjectsAsync(session, new[] { writeObj });
```

**Web:**
```javascript
await client.writeStorageObjects(session, [{
  collection: 'events',
  key: buildStorageKey(event.uid),
  value: JSON.stringify(event)
}]);
```

### Batch Operations

**Unity:**
```csharp
// Save events in batches of 25
await SaveEventsBatch(events, batchSize: 25);
```

**Web:**
```javascript
// Save events in batches of 25
await saveEventsBatch(events, 25);
```

## Key Generation

### Event Key

```csharp
private string BuildStorageKey(string eventUid)
{
    if (string.IsNullOrEmpty(eventUid)) 
        return Guid.NewGuid().ToString("N");
    
    // If UID is short enough, use directly
    if (eventUid.Length <= 128)
        return eventUid;
    
    // Otherwise hash it
    using (var sha = SHA256.Create())
    {
        var bytes = Encoding.UTF8.GetBytes(eventUid);
        var hash = sha.ComputeHash(bytes);
        var sb = new StringBuilder(32);
        for (int i = 0; i < 16; i++)
            sb.Append(hash[i].ToString("x2"));
        return $"vevent_{sb}";
    }
}
```

```javascript
function buildStorageKey(eventUid) {
  if (!eventUid) return generateUUID();
  
  // If UID is short enough, use directly
  if (eventUid.length <= 128) return eventUid;
  
  // Otherwise hash it
  const hash = sha256(eventUid);
  return `vevent_${hash.substring(0, 32)}`;
}
```

## Data Migration

### From Google Event Format

When migrating from Google Calendar API format:

1. Convert Google Event → VEVENT JSON
2. Store in `events` collection
3. Preserve `uid` from Google `id`
4. Map `colorId` to `color` hex value

### Versioning

Storage objects can include a `_version` field for schema migration:

```json
{
  "_version": "1.0.0",
  "uid": "...",
  ...
}
```

## Best Practices

1. **Batch Operations**: Save events in batches (25-50) to avoid rate limits
2. **Minimal Storage**: Store only essential fields in Nakama
3. **Key Hashing**: Hash long UIDs to stay within 128-byte limit
4. **Error Handling**: Implement retry logic for storage operations
5. **Caching**: Cache frequently accessed events locally
