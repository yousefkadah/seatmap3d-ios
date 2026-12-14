import Foundation

/// What a SeatMap3D view shows. A nil value gets the widget's default.
///
/// - Changing `publicKey`, `event`, `externalEvent`, `origin`, `accent`, `widgetUrl`, `maxSeats` or
///   `title` loads the widget again.
/// - Changing `lang` or `theme` switches in place.
public struct SeatMap3DOptions: Equatable, Sendable {
  /// Publishable key (`pk_live_...` or `pk_test_...`).
  public var publicKey: String
  /// SeatMap3D event id. Give this or `externalEvent`.
  public var event: String?
  /// Your own id for the event (the `external_id` you set when creating it).
  public var externalEvent: String?
  /// One of the origins registered for your site in the SeatMap3D dashboard, such as
  /// `https://tickets.example.com`. The app never loads anything from it: the widget only runs as
  /// a page of that origin. With a `pk_test_` key, `http://localhost:<port>` works too.
  public var origin: URL
  /// Nil uses the language set for your site in the SeatMap3D dashboard.
  public var lang: SeatMap3DLang?
  /// Nil uses the widget's default, `.auto`, which follows the buyer's device.
  public var theme: SeatMap3DTheme?
  /// Upper limit on seats per order, below the event's own limit.
  public var maxSeats: Int?
  /// Override the hosted widget's URL (staging, local development).
  public var widgetUrl: URL?
  /// Accessible name of the widget.
  public var title: String?
  /// Your brand color for the widget, as `#rrggbb`. It overrides the color set in the dashboard;
  /// nil uses the dashboard color (or the default gold). The views take a `Color` or `UIColor`.
  public var accent: String?

  public init(
    publicKey: String,
    event: String? = nil,
    externalEvent: String? = nil,
    origin: URL,
    lang: SeatMap3DLang? = nil,
    theme: SeatMap3DTheme? = nil,
    accent: String? = nil,
    maxSeats: Int? = nil,
    widgetUrl: URL? = nil,
    title: String? = nil
  ) {
    self.publicKey = publicKey
    self.event = event
    self.externalEvent = externalEvent
    self.origin = origin
    self.lang = lang
    self.theme = theme
    self.accent = accent
    self.maxSeats = maxSeats
    self.widgetUrl = widgetUrl
    self.title = title
  }

  /// Whether going from `old` to these options needs a new page. `lang` and `theme` switch in place.
  func needsReload(from old: SeatMap3DOptions) -> Bool {
    publicKey != old.publicKey || event != old.event || externalEvent != old.externalEvent
      || origin != old.origin || widgetUrl != old.widgetUrl || maxSeats != old.maxSeats || title != old.title
      || accent.flatMap(AccentColor.normalize) != old.accent.flatMap(AccentColor.normalize)
  }

  /// The normalized origin the host page runs at, or the `invalid_options` error the widget
  /// reports for these options: an origin that isn't one, no key, or no event.
  func validate() -> Result<String, SeatMap3DError> {
    guard let origin = HostPage.normalizeOrigin(origin.absoluteString) else {
      return .failure(SeatMap3DError(
        code: SeatMap3DError.invalidOptions,
        message: "SeatMap3D: origin must be https://host[:port] (registered for your site) "
          + "or http://localhost:<port>; got \"\(origin.absoluteString)\""
      ))
    }
    // The same checks, and messages, as render() in the embed script.
    if publicKey.isEmpty {
      return .failure(SeatMap3DError(code: SeatMap3DError.invalidOptions, message: "SeatMap3D: publicKey is required"))
    }
    if (event ?? "").isEmpty && (externalEvent ?? "").isEmpty {
      return .failure(SeatMap3DError(code: SeatMap3DError.invalidOptions, message: "SeatMap3D: give event or externalEvent"))
    }
    return .success(origin)
  }
}
