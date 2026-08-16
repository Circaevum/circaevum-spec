# Zoom Level Mapping

## Overview

Circaevum supports multiple zoom levels for different time scales. Unity uses Z0/Z1/Z2 naming, while Web uses numeric levels 1-9. This document maps between them.

## Zoom Level Table

| Web Level | Unity Level | Name | Time Span | Description |
|-----------|-------------|------|-----------|-------------|
| 1 | Z0 | Century | 100 years | Planetary orbits, century view |
| 2 | - | Decade | 10 years | Decade view (Web only) |
| 3 | Z1 | Year | 1 year | Months, quarters, trips |
| 4 | - | Quarter | 3 months | Quarter view (Web only) |
| 5 | - | Month | 1 month | Month view (Web only) |
| 6 | - | Lunar | ~29.5 days | Lunar cycle (Web only) |
| 7 | - | Week | 7 days | Week view (Web only) |
| 8 | Z2 | Day | 1 day | Daily events, hours |
| 9 | - | Clock | 1 hour | Hourly view (Web only, extends Z2) |

## Unity Zoom Levels

### Z0 (Century)

- **Time Span**: 100 years
- **Visualization**: Planetary orbits, century helixes
- **Components**: `Z0_PlanetCentury`, `Z0_CenturyHelix`
- **Use Case**: Long-term historical view, planetary motion

### Z1 (Year)

- **Time Span**: 1 year
- **Visualization**: Months, quarters, trips, year labels
- **Components**: `Z1_TimeFrame`, `Z1_PlanetHelix`, `Z1_YearLabelManager`, `Z1_MonthMarkers`
- **Use Case**: Annual planning, trip visualization

### Z2 (Day)

- **Time Span**: 1 day
- **Visualization**: Daily events, hours, day markers
- **Components**: `Z2_DayRenderer`, `Z2_DayMapper`, `Z2_HourMapper`, `Z2_DailyEventRenderer`
- **Use Case**: Daily schedule, hourly events

## Web Zoom Levels

### Level 1 (Century) - Z0 Equivalent

- **Time Span**: 100 years
- **Visualization**: Planetary orbits, century view
- **Implementation**: Uses same algorithms as Unity Z0

### Level 3 (Year) - Z1 Equivalent

- **Time Span**: 1 year
- **Visualization**: Months, quarters, year view
- **Implementation**: Uses same algorithms as Unity Z1

### Level 8 (Day) - Z2 Equivalent

- **Time Span**: 1 day
- **Visualization**: Daily events, hours
- **Implementation**: Uses same algorithms as Unity Z2

### Web-Only Levels

- **Level 2 (Decade)**: 10-year view
- **Level 4 (Quarter)**: 3-month view
- **Level 5 (Month)**: 1-month view
- **Level 6 (Lunar)**: ~29.5-day lunar cycle
- **Level 7 (Week)**: 7-day week view
- **Level 9 (Clock)**: Hourly view (extends Z2)

### Camera mid focus (Web)

Along Sun→Earth, **mid** focus targets the time-marker band for the active zoom (`getFocusMidRadialFrac` in `main.js`):

| Level | Name | Mid focus band |
|-------|------|----------------|
| 4 | Quarter | Month markers |
| 5 | Month | Week markers |
| 6 | Lunar | Month markers |
| 7 | Week | Day markers |
| 8–9 / 0 | Day / Clock / Landing | Day number ↔ day-name mid |

Week/day zooms cycle Earth ↔ mid only (Sun focus disabled).

## Algorithm Sharing

### Shared Algorithms

Both platforms use the same algorithms for:
- Time calculations (`calculateDateHeight`, `getDaysInMonth`, `isLeapYear`)
- Geometry calculations (`getAngle`, `getPosition3D`, `createHelicalCurve`)
- Event positioning (based on date/time)

### Platform-Specific Rendering

- **Unity**: Uses Unity's rendering pipeline, GameObjects, Meshes
- **Web**: Uses Three.js, WebGL rendering

## Zoom Level Selection

### Automatic Selection

Based on time range:
- ≤ 1 hour → Level 9 (Clock)
- ≤ 1 day → Level 8 (Day/Z2)
- ≤ 7 days → Level 7 (Week)
- ≤ 1 month → Level 5 (Month)
- ≤ 3 months → Level 4 (Quarter)
- ≤ 1 year → Level 3 (Year/Z1)
- ≤ 10 years → Level 2 (Decade)
- > 10 years → Level 1 (Century/Z0)

### Manual Selection

Users can manually select zoom levels:
- **Web**: `gl.setZoomLevel(3)`
- **Unity**: `gl.SetZoomLevel(3)` (maps to Z1)

## Cross-Platform Compatibility

### API Mapping

**Web:**
```javascript
gl.setZoomLevel(1); // Century
gl.setZoomLevel(3); // Year
gl.setZoomLevel(8); // Day
```

**Unity:**
```csharp
gl.SetZoomLevel(1); // Maps to Z0
gl.SetZoomLevel(3); // Maps to Z1
gl.SetZoomLevel(8); // Maps to Z2
```

### Event Rendering

Events are rendered at appropriate zoom levels:
- **Z0/Level 1**: Aggregate events by decade/century
- **Z1/Level 3**: Show events by month/quarter
- **Z2/Level 8**: Show individual daily events

## Implementation Notes

1. **Unity Z0/Z1/Z2**: Must be maintained for AVP compatibility
2. **Web Levels**: Can implement all 9 levels
3. **Algorithm Sharing**: Core algorithms documented in `spec/algorithms/`
4. **Rendering**: Platform-specific, but uses same positioning logic
