# Circaevum GL API Contract

## Overview

This document defines the public API contract for Circaevum GL, ensuring compatibility between Web (JavaScript) and Unity (C#) implementations.

## Core API

### Initialization

**Web (JavaScript):**
```javascript
const gl = new CircaevumGL(containerElement, {
  zoomLevel: 2,
  backgroundColor: 0x000814,
  lightMode: false
});
```

**Unity (C#):**
```csharp
var gl = new CircaevumGL(containerGameObject, new Options {
  ZoomLevel = 2,
  BackgroundColor = new Color(0f, 0.031f, 0.078f),
  LightMode = false
});
```

### Layer Management

#### Add Layer

**Web:**
```javascript
gl.addLayer('calendar-1', {
  name: 'My Calendar',
  color: '#9fe1e7',
  visible: true,
  opacity: 1.0
});
```

**Unity:**
```csharp
gl.AddLayer("calendar-1", new LayerConfig {
  Name = "My Calendar",
  Color = new Color(0.624f, 0.882f, 0.906f),
  Visible = true,
  Opacity = 1.0f
});
```

#### Remove Layer

**Web:**
```javascript
gl.removeLayer('calendar-1');
```

**Unity:**
```csharp
gl.RemoveLayer("calendar-1");
```

#### Set Layer Visibility

**Web:**
```javascript
gl.setLayerVisibility('calendar-1', false);
```

**Unity:**
```csharp
gl.SetLayerVisibility("calendar-1", false);
```

#### Update Layer Style

**Web:**
```javascript
gl.updateLayerStyle('calendar-1', {
  color: '#ff0000',
  opacity: 0.5
});
```

**Unity:**
```csharp
gl.UpdateLayerStyle("calendar-1", new LayerStyle {
  Color = Color.red,
  Opacity = 0.5f
});
```

### Event Management

Events use **RFC 5545 VEVENT format** (see `schemas/vevent-rfc5545.md`).

#### Add Events

**Web:**
```javascript
const events = [
  {
    uid: 'event-1@example.com',
    dtstart: { dateTime: '2024-01-15T10:00:00Z' },
    dtend: { dateTime: '2024-01-15T11:00:00Z' },
    summary: 'Meeting',
    status: 'CONFIRMED'
  }
];

gl.addEvents('calendar-1', events);
```

**Unity:**
```csharp
var events = new VEvent[] {
  new VEvent {
    Uid = "event-1@example.com",
    DtStart = new DateTime(2024, 1, 15, 10, 0, 0, DateTimeKind.Utc),
    DtEnd = new DateTime(2024, 1, 15, 11, 0, 0, DateTimeKind.Utc),
    Summary = "Meeting",
    Status = EventStatus.Confirmed
  }
};

gl.AddEvents("calendar-1", events);
```

#### Remove Events

**Web:**
```javascript
gl.removeEvents('calendar-1', ['event-1@example.com']);
```

**Unity:**
```csharp
gl.RemoveEvents("calendar-1", new[] { "event-1@example.com" });
```

#### Update Events

**Web:**
```javascript
gl.updateEvents('calendar-1', updatedEvents);
```

**Unity:**
```csharp
gl.UpdateEvents("calendar-1", updatedEvents);
```

### Navigation

#### Set Zoom Level

**Web:**
```javascript
gl.setZoomLevel(3); // 1-9
```

**Unity:**
```csharp
gl.SetZoomLevel(3); // Maps: 1→Z0, 3→Z1, 8→Z2
```

**Zoom Level Mapping:**
- Web 1 = Unity Z0 (Century)
- Web 3 = Unity Z1 (Year)
- Web 8 = Unity Z2 (Day)

#### Navigate to Time

**Web:**
```javascript
gl.navigateToTime(new Date('2024-01-15T10:00:00Z'));
```

**Unity:**
```csharp
gl.NavigateToTime(new DateTime(2024, 1, 15, 10, 0, 0, DateTimeKind.Utc));
```

#### Fit to Layer

**Web:**
```javascript
gl.fitToLayer('calendar-1');
```

**Unity:**
```csharp
gl.FitToLayer("calendar-1");
```

## Data Models

### VEvent (RFC 5545)

See `schemas/vevent-rfc5545.md` for full specification.

### LayerConfig

**Web:**
```typescript
interface LayerConfig {
  name: string;
  color?: string;
  visible?: boolean;
  opacity?: number;
  filter?: FilterConfig;
}
```

**Unity:**
```csharp
public class LayerConfig {
    public string Name { get; set; }
    public Color? Color { get; set; }
    public bool? Visible { get; set; }
    public float? Opacity { get; set; }
    public FilterConfig Filter { get; set; }
}
```

## Events (Callbacks)

### Layer Events

**Web:**
```javascript
gl.on('layerAdded', (layerId, config) => { });
gl.on('layerRemoved', (layerId) => { });
gl.on('layerVisibilityChanged', (layerId, visible) => { });
```

**Unity:**
```csharp
gl.OnLayerAdded += (layerId, config) => { };
gl.OnLayerRemoved += (layerId) => { };
gl.OnLayerVisibilityChanged += (layerId, visible) => { };
```

### Event Events

**Web:**
```javascript
gl.on('eventsAdded', (layerId, events) => { });
gl.on('eventsRemoved', (layerId, eventIds) => { });
gl.on('eventsUpdated', (layerId, events) => { });
```

**Unity:**
```csharp
gl.OnEventsAdded += (layerId, events) => { };
gl.OnEventsRemoved += (layerId, eventIds) => { };
gl.OnEventsUpdated += (layerId, events) => { };
```

### Navigation Events

**Web:**
```javascript
gl.on('zoomChanged', (level) => { });
gl.on('timeChanged', (date) => { });
```

**Unity:**
```csharp
gl.OnZoomChanged += (level) => { };
gl.OnTimeChanged += (date) => { };
```

## Error Handling

**Web:**
```javascript
try {
  gl.addEvents('calendar-1', events);
} catch (error) {
  console.error('Failed to add events:', error);
}
```

**Unity:**
```csharp
try {
    gl.AddEvents("calendar-1", events);
} catch (Exception ex) {
    Debug.LogError($"Failed to add events: {ex.Message}");
}
```

## Platform-Specific Extensions

### Web Extensions

- `gl.setLightMode(enabled)` - Toggle light/dark mode
- `gl.setViewMode(mode)` - Set view angle (0=angled, 1=top-down, 2=bottom-up)
- `gl.enableWebXR()` - Enable WebXR support

### Unity Extensions

- `gl.SetZoomLevelZ0()` - Direct Z0 access
- `gl.SetZoomLevelZ1()` - Direct Z1 access
- `gl.SetZoomLevelZ2()` - Direct Z2 access
- `gl.EnableVR()` - Enable VR support

## Versioning

API version is tracked in:
- Web: `CircaevumGL.VERSION`
- Unity: `CircaevumGL.Version`

Current version: `1.0.0`
