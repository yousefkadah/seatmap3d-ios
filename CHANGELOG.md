## 0.3.0

- View mode: `onSeatView` on `SeatMap3DView` and `SeatMap3DUIView` gets a `SeatMap3DViewedSeat` (`id`, `section`, `sectionLabel`, `row`, `number`, `rowLabel`, `seatLabel`) each time a visitor opens the view from a seat. It never runs in book mode.

## 0.2.0

- View-only mode: `mode` (`SeatMap3DMode`: `.book`, the default, or `.view`) on `SeatMap3DView`, `SeatMap3DUIView` and `SeatMap3DOptions`. In view mode the widget only shows the hall and the view from any seat, with no prices, availability, holds or checkout; the selection, checkout and hold-expired callbacks never run and `maxSeats` is ignored. `venue` (`ven_...`) and `layout` (`lay_...`) show a venue from the SeatMap3D library without an event (view mode only; in book mode a venue alone is reported as `invalid_options`). Changing `mode`, `venue` or `layout` reloads the widget.
- `SeatMap3DReady` has `mode`, `venueId` and `layoutId`. `eventId` and `eventName` are empty when a venue is shown without an event.
- The built-in embed script is updated for view mode.

## 0.1.0

- First version: `SeatMap3DView` (SwiftUI), `SeatMap3DUIView` (UIKit), `SeatMap3DController`, and `Codable` models for the widget's events.
