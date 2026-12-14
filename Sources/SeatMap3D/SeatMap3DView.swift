#if canImport(SwiftUI) && canImport(UIKit) && canImport(WebKit)
import SwiftUI
import UIKit

/// The SeatMap3D seat picker for SwiftUI.
///
/// ```swift
/// import SeatMap3D
///
/// SeatMap3DView(
///   publicKey: "pk_live_...",
///   externalEvent: show.id,
///   origin: URL(string: "https://tickets.example.com")!,
///   onCheckout: { selection in startCheckout(holdId: selection.holdId) }
/// )
/// ```
///
/// The widget runs as a page of `origin`, one of the origins registered for your site, so the
/// SeatMap3D API accepts your publishable key exactly as on your website. When the buyer presses
/// "Continue", `onCheckout` gets the selection: send its `holdId` to your server, which verifies
/// and books the hold with your secret key.
///
/// With `mode: .view` it only shows the hall, with no booking: visitors look around and see the
/// view from any seat. Give `event` or `externalEvent` for an event's hall, or `venue` for a venue
/// from the SeatMap3D library.
///
/// - Changing `publicKey`, `event`, `externalEvent`, `mode`, `venue`, `layout`, `origin`, `accent`,
///   `widgetUrl`, `maxSeats` or `title` loads the widget again.
/// - Changing `lang` or `theme` switches in place.
/// - Callbacks are read from the latest update, so inline closures are fine.
/// - The view fills the space it is offered, or is 640 points tall where the height is unlimited
///   (in a `ScrollView`). Use `.frame(height:)` to size it.
public struct SeatMap3DView: UIViewRepresentable {
  private let options: SeatMap3DOptions
  private let controller: SeatMap3DController?
  private let onReady: ((SeatMap3DReady) -> Void)?
  private let onSelectionChange: ((SeatMap3DSelection) -> Void)?
  private let onCheckout: ((SeatMap3DSelection) -> Void)?
  private let onHoldExpired: (() -> Void)?
  private let onError: ((SeatMap3DError) -> Void)?
  private let onExternalLink: ((URL) -> Void)?
  private let onSeatView: ((SeatMap3DViewedSeat) -> Void)?

  /// - Parameters:
  ///   - publicKey: Publishable key (`pk_live_...` or `pk_test_...`).
  ///   - event: SeatMap3D event id. Give this or `externalEvent` (or, in view mode, `venue`).
  ///   - externalEvent: Your own id for the event (the `external_id` you set when creating it).
  ///   - mode: `.book` (the default) sells seats. `.view` only shows the hall and the view from any
  ///     seat, with no prices, availability, holds or checkout; the selection, checkout and
  ///     hold-expired callbacks never run, and `maxSeats` is ignored.
  ///   - venue: View mode without an event: a venue from the SeatMap3D library (`ven_...`).
  ///   - layout: One of the venue's layouts (`lay_...`). Nil shows the venue's first layout.
  ///   - origin: A registered origin of your site, `https://host[:port]`. The app never loads
  ///     anything from it. With a `pk_test_` key, `http://localhost:<port>` works too.
  ///   - lang: Nil uses the language set for your site in the dashboard.
  ///   - theme: Nil uses the widget's default, `.auto`, which follows the device.
  ///   - accent: Your brand color for the widget (alpha is dropped). Nil uses the dashboard color.
  ///   - maxSeats: Upper limit on seats per order, below the event's own limit.
  ///   - widgetUrl: Override the hosted widget's URL (staging, local development).
  ///   - title: Accessible name of the widget.
  ///   - controller: Switches language or theme, or clears the selection, from your code.
  ///   - onReady: The widget loaded the event.
  ///   - onSelectionChange: The selection changed (seats added or removed, or the hold renewed).
  ///   - onCheckout: The buyer pressed "Continue". Send `selection.holdId` to your server.
  ///   - onHoldExpired: The hold ran out and the seats were released.
  ///   - onError: Something went wrong. An invalid `origin`, a missing key or event, or a `venue`
  ///     without `mode: .view`, is `invalid_options`.
  ///   - onExternalLink: The buyer tapped a link in the widget. The web view stays on the seat
  ///     map. Without a handler the link opens in the system browser.
  ///   - onSeatView: View mode: a visitor opened the view from a seat. Never runs in book mode.
  public init(
    publicKey: String,
    event: String? = nil,
    externalEvent: String? = nil,
    mode: SeatMap3DMode = .book,
    venue: String? = nil,
    layout: String? = nil,
    origin: URL,
    lang: SeatMap3DLang? = nil,
    theme: SeatMap3DTheme? = nil,
    accent: Color? = nil,
    maxSeats: Int? = nil,
    widgetUrl: URL? = nil,
    title: String? = nil,
    controller: SeatMap3DController? = nil,
    onReady: ((SeatMap3DReady) -> Void)? = nil,
    onSelectionChange: ((SeatMap3DSelection) -> Void)? = nil,
    onCheckout: ((SeatMap3DSelection) -> Void)? = nil,
    onHoldExpired: (() -> Void)? = nil,
    onError: ((SeatMap3DError) -> Void)? = nil,
    onExternalLink: ((URL) -> Void)? = nil,
    onSeatView: ((SeatMap3DViewedSeat) -> Void)? = nil
  ) {
    self.init(
      options: SeatMap3DOptions(
        publicKey: publicKey, event: event, externalEvent: externalEvent, mode: mode, venue: venue,
        layout: layout, origin: origin, lang: lang, theme: theme, accent: accent.flatMap(AccentColor.hex),
        maxSeats: maxSeats, widgetUrl: widgetUrl, title: title
      ),
      controller: controller,
      onReady: onReady,
      onSelectionChange: onSelectionChange,
      onCheckout: onCheckout,
      onHoldExpired: onHoldExpired,
      onError: onError,
      onExternalLink: onExternalLink,
      onSeatView: onSeatView
    )
  }

  /// The same view from a `SeatMap3DOptions` value.
  public init(
    options: SeatMap3DOptions,
    controller: SeatMap3DController? = nil,
    onReady: ((SeatMap3DReady) -> Void)? = nil,
    onSelectionChange: ((SeatMap3DSelection) -> Void)? = nil,
    onCheckout: ((SeatMap3DSelection) -> Void)? = nil,
    onHoldExpired: (() -> Void)? = nil,
    onError: ((SeatMap3DError) -> Void)? = nil,
    onExternalLink: ((URL) -> Void)? = nil,
    onSeatView: ((SeatMap3DViewedSeat) -> Void)? = nil
  ) {
    self.options = options
    self.controller = controller
    self.onReady = onReady
    self.onSelectionChange = onSelectionChange
    self.onCheckout = onCheckout
    self.onHoldExpired = onHoldExpired
    self.onError = onError
    self.onExternalLink = onExternalLink
    self.onSeatView = onSeatView
  }

  public func makeUIView(context: Context) -> SeatMap3DUIView {
    let view = SeatMap3DUIView(controller: controller)
    update(view)
    return view
  }

  public func updateUIView(_ view: SeatMap3DUIView, context: Context) {
    update(view)
  }

  public static func dismantleUIView(_ view: SeatMap3DUIView, coordinator: ()) {
    view.tearDown()
  }

  @available(iOS 16.0, *)
  public func sizeThatFits(_ proposal: ProposedViewSize, uiView: SeatMap3DUIView, context: Context) -> CGSize? {
    let height = proposal.height.flatMap { $0.isFinite ? $0 : nil } ?? 640
    let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? 320
    return CGSize(width: width, height: height)
  }

  private func update(_ view: SeatMap3DUIView) {
    // Callbacks first, so an error from loading new options reaches the current ones.
    view.onReady = onReady
    view.onSelectionChange = onSelectionChange
    view.onCheckout = onCheckout
    view.onHoldExpired = onHoldExpired
    view.onError = onError
    view.onExternalLink = onExternalLink
    view.onSeatView = onSeatView
    if view.controller !== controller { view.controller = controller }
    if view.options != options { view.options = options }
  }
}
#endif
