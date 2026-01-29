# Circaevum Specification

## Overview

This directory contains the **shared specification** for Circaevum, applicable to both **Unity** and **Web** implementations. These specifications define:

- Data formats (RFC 5545 VEVENT)
- API contracts
- Storage schemas
- Algorithms
- Zoom level mappings

## Directory Structure

```
spec/
├── schemas/          # Data format specifications
│   └── vevent-rfc5545.md  # RFC 5545 VEVENT format (iCalendar)
├── api/              # API contracts
│   ├── api-contract.md    # Public API definitions (Web + Unity)
│   └── zoom-levels.md     # Zoom level mapping (Web 1-9 ↔ Unity Z0/Z1/Z2)
├── algorithms/       # Algorithm specifications
│   ├── time-calculations.md    # Time calculation algorithms
│   └── event-positioning.md    # Event positioning logic
└── nakama/          # Nakama storage schema
    └── storage-schema.md       # Storage structure and operations
```

## Purpose

This specification ensures:

1. **Cross-Platform Compatibility**: Both Unity and Web implementations follow the same data formats and API contracts
2. **Shared Understanding**: Clear documentation of formats, algorithms, and storage structures
3. **Parallel Development**: Teams can work independently while maintaining compatibility
4. **Version Control**: Specifications can be versioned and updated independently of implementations

## Usage

### For Unity Developers

Reference these specs when:
- Implementing VEVENT data models
- Creating API classes
- Implementing Nakama storage operations
- Adding new zoom level renderers

**Example:**
```csharp
// Reference: spec/schemas/vevent-rfc5545.md
public class VEvent {
    public string Uid { get; set; }  // RFC 5545 UID
    public DateTime? DtStart { get; set; }  // RFC 5545 DTSTART
    // ...
}
```

### For Web Developers

Reference these specs when:
- Implementing VEVENT adapters
- Building the public API
- Implementing Nakama client
- Creating event renderers

**Example:**
```javascript
// Reference: spec/schemas/vevent-rfc5545.md
class VEvent {
  constructor(data) {
    this.uid = data.uid;  // RFC 5545 UID
    this.dtstart = data.dtstart;  // RFC 5545 DTSTART
    // ...
  }
}
```

## Key Specifications

### VEVENT Format (RFC 5545)

**Location**: `schemas/vevent-rfc5545.md`

Circaevum uses **RFC 5545 iCalendar VEVENT format** as the standard event data format. This ensures compatibility with Google Calendar API and other iCalendar-compliant systems.

### API Contract

**Location**: `api/api-contract.md`

Defines the public API for Circaevum GL, ensuring both Unity and Web implementations have matching method signatures and behavior.

### Zoom Level Mapping

**Location**: `api/zoom-levels.md`

Maps between Web zoom levels (1-9) and Unity zoom levels (Z0, Z1, Z2), ensuring consistent behavior across platforms.

### Nakama Storage Schema

**Location**: `nakama/storage-schema.md`

Defines how events, tokens, and user data are stored in Nakama, ensuring both platforms use the same storage structure.

## Versioning

Specifications are versioned independently of implementations. When updating specs:

1. Document breaking changes
2. Provide migration guides
3. Update both Unity and Web implementations
4. Test cross-platform compatibility

## Contributing

When adding or modifying specifications:

1. Update relevant spec files
2. Ensure both platforms can implement the spec
3. Document any platform-specific considerations
4. Update this README if adding new directories
# Test update
