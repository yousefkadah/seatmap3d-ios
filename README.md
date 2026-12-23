> **This package is now Seat3DMap.** Use [seat3dmap-ios](https://github.com/yousefkadah/seat3dmap-ios).
> This repository is no longer updated, and its versions don't work with today's widget.

# SeatMap3D for iOS

The SeatMap3D 3D "view from your seat" picker for iPhone and iPad apps, in SwiftUI or UIKit, on `WKWebView`. iOS 15 and later.

In Xcode: **File → Add Package Dependencies…**, enter `https://github.com/yousefkadah/seatmap3d-ios` and choose **Up to Next Major** from `0.3.0`. Or in `Package.swift`:

```swift
dependencies: [
  .package(url: "https://github.com/yousefkadah/seatmap3d-ios", from: "0.3.0"),
],
targets: [
  .target(name: "Tickets", dependencies: [.product(name: "SeatMap3D", package: "seatmap3d-ios")]),
]
```

## How it works

The publishable key only works from the origins you registered for your site, and the widget talks to the page that embeds it with `postMessage`. So the view loads a small host page with `loadHTMLString(html, baseURL: origin)`. The page runs as a page of your registered origin (`https://tickets.example.com`) and calls the same `render()` your website uses. The app never requests anything from that origin; it only uses it as the page's identity.

The embed script is built into the package, so nothing loads from a CDN. The widget itself loads from the hosted widget URL (or `widgetUrl`). Only the host page itself can send messages to the app: the view ignores messages from the widget iframe and anything it loads.

## Example

```swift
import SeatMap3D

SeatMap3DView(
  publicKey: "pk_live_...",
  externalEvent: show.id,
  origin: URL(string: "https://tickets.example.com")!,
  onCheckout: { selection in startCheckout(holdId: selection.holdId) }
)
```

Send only the hold id to your own backend:

```swift
func startCheckout(holdId: String?) {
  guard let holdId else { return }
  var request = URLRequest(url: URL(string: "https://api.tickets.example.com/checkout")!)
  request.httpMethod = "POST"
  request.setValue("application/json", forHTTPHeaderField: "Content-Type")
  request.httpBody = try? JSONEncoder().encode(["holdId": holdId])
  Task {
    let (_, response) = try await URLSession.shared.data(for: request)
    // ...check the response, then continue to your payment screen
  }
}
```

Your server verifies the hold with the **secret key**, which never ships in the app:

```ts
// POST /checkout  { holdId }
import { SeatMap3D } from '@seatmap3d/node'
const seatmap = new SeatMap3D(process.env.SEATMAP3D_SECRET_KEY!)

const hold = await seatmap.holds.get(req.body.holdId)
if (hold.status !== 'active') return res.status(409).json({ error: 'seats_released' })
const order = await createOrder(hold) // hold.seats, hold.total in hold.currency's minor unit
// After payment: seatmap.holds.book(hold.id, { order_ref: order.id }, { idempotencyKey: `order-${order.id}` })
```

Never trust seats or prices sent by the app; read them from the hold. A full screen is in [`Example/SeatMap3DExample/SeatMap3DExampleApp.swift`](Example/SeatMap3DExample/SeatMap3DExampleApp.swift).

### UIKit

```swift
let seatMap = SeatMap3DUIView(
  publicKey: "pk_live_...",
  externalEvent: show.id,
  origin: URL(string: "https://tickets.example.com")!
)
seatMap.onCheckout = { selection in startCheckout(holdId: selection.holdId) }
view.addSubview(seatMap)  // and constrain it; without a height constraint it is 640 points tall
```

`SeatMap3DUIView` also works from a storyboard: set `options` (a `SeatMap3DOptions`) in code. Change `options` to load another event; changing only `lang` or `theme` in it switches in place.

## Parameters

| Parameter | |
| --- | --- |
| `publicKey` | Required. `pk_live_...` or `pk_test_...`. |
| `event` / `externalEvent` | One of them is required: the SeatMap3D event id, or your own id for it. In view mode, `venue` works instead. |
| `mode` | `SeatMap3DMode` `.book` (the default) sells seats. `.view` only shows the hall: see [View only](#view-only). |
| `venue` | View mode without an event: a venue from the SeatMap3D library (`ven_...`, listed on the dashboard's Venues page). Ignored when `event` or `externalEvent` is given. |
| `layout` | One of the venue's layouts (`lay_...`). Nil shows the venue's first layout. |
| `origin` | Required. A registered origin of your site, `https://host[:port]`. With a `pk_test_` key, `http://localhost:<port>` also works. |
| `lang` | `SeatMap3DLang` `.he` `.en` `.ar` `.ru` `.fr` `.hi`. Nil uses the language set for your site in the dashboard. `lang.isRTL` is true for `.he` and `.ar`. |
| `theme` | `SeatMap3DTheme` `.auto` (the widget's default, follows the device), `.light`, `.dark`. |
| `accent` | Your brand color for the widget: a SwiftUI `Color` (UIKit: `UIColor`). It is sent as `#rrggbb` (alpha dropped) and overrides the color set in the dashboard. Nil uses the dashboard color, or the default gold. |
| `maxSeats` | Upper limit on seats per order, below the event's own limit. |
| `widgetUrl` | Override the hosted widget's URL (staging, local development). |
| `title` | Accessible name of the widget. |
| `controller` | A `SeatMap3DController`. |
| `onReady` | `SeatMap3DReady`: `eventId`, `eventName`, `venueName`, `lang`, `mode`, `venueId`, `layoutId`. `eventId` and `eventName` are empty when a venue is shown without an event. |
| `onSelectionChange` | `SeatMap3DSelection`: `holdId`, `seats`, `total`, `currency`, `expiresAt`, on every change. |
| `onCheckout` | The same, when the buyer presses *Continue*. Send `holdId` to your server. |
| `onHoldExpired` | The hold ran out and the seats were released. |
| `onError` | `SeatMap3DError`: `code`, `message`. An invalid `origin`, a missing key or event, or a `venue` without `mode: .view` is `invalid_options`. |
| `onExternalLink` | The buyer tapped a link in the widget (venue sources, map attribution). The web view stays on the seat map. Without a handler the link opens in the system browser. |
| `onSeatView` | View mode only. `SeatMap3DViewedSeat`: `id`, `section`, `sectionLabel`, `row`, `number`, `rowLabel`, `seatLabel`, when a visitor opens the view from a seat. |

Prices (`seat.price`, `total`) are integers in the minor unit of the event's `currency`: agorot for ILS, fils for AED. `expiresAt` is a `Date`. `holdId` is nil while nothing is selected. The models are `Codable`; encoding a selection gives the widget's own JSON, with `expiresAt` as an ISO-8601 time.

- Changing `publicKey`, `event`, `externalEvent`, `mode`, `venue`, `layout`, `origin`, `accent`, `widgetUrl`, `maxSeats` or `title` reloads the widget.
- Changing `lang` or `theme` switches in place. Setting `lang` back to nil keeps the current language.
- Callbacks are read from the latest update, so inline closures are fine.
- The view fills the space it is offered, or is 640 points tall where the height is unlimited (in a `ScrollView`). Use `.frame(height:)` to size it.
- The widget takes every gesture that starts on it, so it can rotate and zoom inside a scroll view.
- If iOS ends the web view's content process (memory pressure), the widget loads again with the language and theme it showed.
- `SeatMap3DUIView.isInspectable` turns on Safari's Web Inspector for the widget (iOS 16.4 and later).

## View only

To let visitors look around a hall in 3D and see the view from any seat, with no prices, no availability and no booking, pass `mode: .view`. Show an event's hall with `event` or `externalEvent`, or a venue from the library with `venue` (and `layout` for one of its layouts):

```swift
SeatMap3DView(
  publicKey: "pk_live_...",
  mode: .view,
  venue: "ven_shoham_arts",
  origin: URL(string: "https://tickets.example.com")!,
  onSeatView: { seat in print("\(seat.sectionLabel), row \(seat.rowLabel), seat \(seat.seatLabel)") }
)
```

In view mode the widget holds nothing: `onSelectionChange`, `onCheckout` and `onHoldExpired` never run, and `maxSeats` is ignored. `onSeatView` runs each time a visitor opens the view from a seat, from the list, the row strip or the 3D map; `rowLabel` and `seatLabel` are as the venue's chart prints them (`12` or `א`, `7` or `A1`). `onReady` and `onError` work as usual. In book mode a `venue` alone is refused with an `invalid_options` error.

## Controller

```swift
@State private var seats = SeatMap3DController()

SeatMap3DView(publicKey: ..., externalEvent: ..., origin: ..., controller: seats)

seats.setLang(.en)
seats.setTheme(.dark)
seats.clearSelection()
```

Calls made before the widget has loaded are delivered once it is ready. Use the controller on the main thread.

## Platform setup

- **iOS:** nothing for `https` widgets. App Transport Security blocks plain `http`.
- **Local testing only:** to load a widget from `http://localhost`, add `NSAppTransportSecurity` → `NSAllowsLocalNetworking` to the Info.plist of your debug build. Keep it out of release builds. The example app does this in `SeatMap3DExample-Debug-Info.plist`.

## Local development

Run the widget locally (`npm run dev -w @seatmap3d/widget`) and open `Example/SeatMap3DExample.xcodeproj`. The demo key `pk_test_demo` needs no backend. The example uses `pk_test_demo`, origin `http://localhost:8080` and the widget at `http://localhost:5173/`; set environment variables in the scheme to change them (`SEATMAP3D_PUBLIC_KEY`, `SEATMAP3D_ORIGIN`, `SEATMAP3D_EVENT`, `SEATMAP3D_VENUE` for the view-only screen, `SEATMAP3D_WIDGET_URL`, empty for the hosted widget, and `CHECKOUT_URL`). From the command line:

```sh
cd Example
xcodebuild -project SeatMap3DExample.xcodeproj -scheme SeatMap3DExample \
  -destination 'platform=iOS Simulator,name=iPhone 17' -derivedDataPath build build
xcrun simctl install booted build/Build/Products/Debug-iphonesimulator/SeatMap3DExample.app
SIMCTL_CHILD_SEATMAP3D_WIDGET_URL=http://127.0.0.1:5173/ xcrun simctl launch booted com.seatmap3d.example
```

## Development

This package is developed in the SeatMap3D monorepo (`packages/ios`), next to the embed script and the widget; the public repository is the published copy of each version, made by `scripts/release-native-sdk.mjs` there. The commands below, and the widget's dev server above, run in the monorepo.

```sh
node scripts/sync-embed.mjs   # inline packages/embed/dist/seatmap3d.js into Sources/SeatMap3D/EmbedScript.generated.swift
                              # (--build builds the embed first; --check fails if the file is out of date)
swift build                   # the models, bridge and host page also build for macOS
swift test                    # message parsing, option validation, host page HTML, controller
xcodebuild -scheme SeatMap3D -destination 'generic/platform=iOS Simulator' build
```
