# VEVENT Format Specification (RFC 5545)

## Overview

Circaevum uses **iCalendar VEVENT format (RFC 5545)** as the standard event data format. This is the same format that Google Calendar uses internally, ensuring compatibility with Google Calendar API responses.

## RFC 5545 VEVENT Structure

### Core Properties

```icalendar
BEGIN:VEVENT
UID:unique-event-id@example.com
DTSTART:20240115T100000Z
DTEND:20240115T110000Z
SUMMARY:Event Title
DESCRIPTION:Event description text
LOCATION:Event location
STATUS:CONFIRMED
CREATED:20240101T000000Z
LAST-MODIFIED:20240110T000000Z
DTSTAMP:20240110T000000Z
END:VEVENT
```

### Property Definitions

| Property | Required | Type | Description |
|----------|----------|------|-------------|
| `UID` | Yes | Text | Unique identifier (globally unique) |
| `DTSTART` | Yes | DateTime | Start date/time |
| `DTEND` | No | DateTime | End date/time (or use DURATION) |
| `DURATION` | No | Duration | Event duration (alternative to DTEND) |
| `SUMMARY` | No | Text | Event title/summary |
| `DESCRIPTION` | No | Text | Event description |
| `LOCATION` | No | Text | Event location |
| `STATUS` | No | Enum | CONFIRMED, TENTATIVE, CANCELLED |
| `CREATED` | No | DateTime | Creation timestamp |
| `LAST-MODIFIED` | No | DateTime | Last modification timestamp |
| `DTSTAMP` | No | DateTime | Instance creation timestamp |
| `RRULE` | No | Recurrence | Recurrence rule |
| `EXDATE` | No | DateTime[] | Exception dates |
| `CATEGORIES` | No | Text[] | Event categories |
| `COLOR` | No | Text | Event color (extension) |
| `CLASS` | No | Enum | PUBLIC, PRIVATE, CONFIDENTIAL |

### DateTime Formats

**Date-Time (UTC):**
```
DTSTART:20240115T100000Z
```

**Date-Time (Local with Timezone):**
```
DTSTART;TZID=America/New_York:20240115T100000
```

**Date (All-Day):**
```
DTSTART;VALUE=DATE:20240115
DTEND;VALUE=DATE:20240116
```

### Duration Format

```
DURATION:PT1H30M  (1 hour 30 minutes)
DURATION:P1D      (1 day)
DURATION:P1W       (1 week)
```

## JSON Representation

For API and storage, we use a JSON representation of VEVENT:

```json
{
  "uid": "unique-event-id@example.com",
  "dtstart": {
    "dateTime": "2024-01-15T10:00:00Z",
    "timeZone": "UTC"
  },
  "dtend": {
    "dateTime": "2024-01-15T11:00:00Z",
    "timeZone": "UTC"
  },
  "summary": "Event Title",
  "description": "Event description text",
  "location": "Event location",
  "status": "CONFIRMED",
  "created": "2024-01-01T00:00:00Z",
  "lastModified": "2024-01-10T00:00:00Z",
  "dtstamp": "2024-01-10T00:00:00Z",
  "rrule": null,
  "exdate": [],
  "categories": [],
  "color": "#9fe1e7",
  "class": "PUBLIC"
}
```

### All-Day Event Format

```json
{
  "uid": "all-day-event@example.com",
  "dtstart": {
    "date": "2024-01-15"
  },
  "dtend": {
    "date": "2024-01-16"
  },
  "summary": "All-Day Event",
  "status": "CONFIRMED"
}
```

## Google Calendar API Compatibility

Google Calendar API returns events in a format that closely matches RFC 5545. Our adapter converts Google's format to our standard VEVENT JSON:

### Google Format → VEVENT JSON

| Google Property | VEVENT Property | Notes |
|----------------|-----------------|-------|
| `id` | `uid` | Google ID becomes UID |
| `summary` | `summary` | Direct mapping |
| `description` | `description` | Direct mapping |
| `location` | `location` | Direct mapping |
| `start.dateTime` | `dtstart.dateTime` | Convert to ISO 8601 |
| `start.date` | `dtstart.date` | All-day event |
| `end.dateTime` | `dtend.dateTime` | Convert to ISO 8601 |
| `end.date` | `dtend.date` | All-day event |
| `status` | `status` | CONFIRMED, TENTATIVE, CANCELLED |
| `created` | `created` | ISO 8601 timestamp |
| `updated` | `lastModified` | ISO 8601 timestamp |
| `colorId` | `color` | Map Google color IDs to hex |

## Storage Format (Nakama)

Events are stored in Nakama with:

- **Collection**: `"events"`
- **Key**: `"vevent_{uid_hash}"` or `uid` (if short enough)
- **Value**: JSON serialized VEVENT (minimal fields for efficiency)

### Minimal Storage Format

```json
{
  "uid": "unique-event-id@example.com",
  "dtstart": "2024-01-15T10:00:00Z",
  "dtend": "2024-01-15T11:00:00Z",
  "summary": "Event Title",
  "status": "CONFIRMED"
}
```

## Validation Rules

1. **UID**: Must be globally unique, non-empty
2. **DTSTART**: Required, must be valid date/time
3. **DTEND or DURATION**: At least one required if event has duration
4. **DTEND**: Must be after DTSTART if both present
5. **STATUS**: Must be one of: CONFIRMED, TENTATIVE, CANCELLED
6. **DateTime**: Must be valid ISO 8601 format

## Platform Implementations

### Unity (C#)

```csharp
// Use Google.Apis.Calendar.v3.Data.Event as base
// Convert to VEVENT JSON for storage
public class VEventAdapter {
    public static VEventJson FromGoogleEvent(Event googleEvent) { }
    public static Event ToGoogleEvent(VEventJson vevent) { }
}
```

### Web (JavaScript)

```javascript
// Use RFC 5545 VEVENT format
class VEvent {
  constructor(data) {
    this.uid = data.uid;
    this.dtstart = data.dtstart;
    this.dtend = data.dtend;
    // ...
  }
  
  static fromGoogleEvent(googleEvent) { }
  toICalendar() { }
  toJSON() { }
}
```

## References

- [RFC 5545 - iCalendar](https://tools.ietf.org/html/rfc5545)
- [RFC 5545 Section 3.6.1 - Event Component](https://tools.ietf.org/html/rfc5545#section-3.6.1)
- [Google Calendar API - Events](https://developers.google.com/calendar/api/v3/reference/events)
