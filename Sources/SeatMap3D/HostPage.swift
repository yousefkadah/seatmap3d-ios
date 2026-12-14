// The host page: a small HTML document that the web view loads with the partner's registered
// origin as its base URL. It runs the embed's own render(), so the widget URL, the `origin`
// parameter, the postMessage protocol and the checkout behave exactly as on a web page.
import Foundation

enum HostPage {
  /// The `WKScriptMessageHandler` the host page posts to.
  static let bridgeChannel = "SeatMap3DiOS"
  /// The object the host page puts on `window` for commands from the app.
  static let hostObject = "SeatMap3DHost"
  /// `source` of every message the host page sends to the app.
  static let bridgeSource = "seatmap3d-bridge"
  static let bridgeVersion = 1

  private static let localHosts: Set<String> = ["localhost", "127.0.0.1", "::1", "[::1]"]

  /// `scheme://host[:port]` of a parsed URL, lowercased, without a default port.
  private static func originOf(_ c: URLComponents) -> String? {
    guard let scheme = c.scheme?.lowercased(), var host = c.host?.lowercased(), !host.isEmpty else { return nil }
    if host.contains(":") && !host.hasPrefix("[") { host = "[\(host)]" }
    var port = ""
    if let p = c.port, !((scheme == "https" && p == 443) || (scheme == "http" && p == 80)) { port = ":\(p)" }
    return "\(scheme)://\(host)\(port)"
  }

  /// The origin the host page runs at, normalized (`https://tickets.example.com`), or nil when
  /// `origin` isn't one: it must be `https://host[:port]` with no path, or `http://localhost:<port>`
  /// (also 127.0.0.1 and [::1]) for testing with a `pk_test_` key.
  static func normalizeOrigin(_ origin: String) -> String? {
    let trimmed = origin.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty, trimmed.rangeOfCharacter(from: .whitespacesAndNewlines) == nil,
          let c = URLComponents(string: trimmed), let host = c.host?.lowercased(), !host.isEmpty,
          c.user == nil, c.password == nil, c.query == nil, c.fragment == nil,
          c.path.isEmpty || c.path == "/"
    else { return nil }
    switch c.scheme?.lowercased() {
    case "https": return originOf(c)
    case "http" where localHosts.contains(host): return originOf(c)
    default: return nil
    }
  }

  /// The base URL to load the host page with: the origin with a trailing slash.
  static func baseURL(for origin: String) -> URL? { URL(string: "\(origin)/") }

  /// Whether the web view may load `url` in its main frame. Only the host page itself (its base
  /// URL or about:blank) and the widget's own origin are allowed; anything else, such as a link the
  /// buyer taps, belongs in the system browser.
  static func isAllowedNavigation(_ url: String, origin: String, widgetUrl: String) -> Bool {
    if url == "about:blank" || url == "about:srcdoc" { return true }
    guard let c = URLComponents(string: url), let scheme = c.scheme?.lowercased(),
          scheme == "http" || scheme == "https", let target = originOf(c)
    else { return false }
    if target == origin && (c.path.isEmpty || c.path == "/") && c.query == nil { return true }
    guard let widget = URLComponents(string: widgetUrl).flatMap(originOf) else { return false }
    return target == widget
  }

  /// JSON that is safe inside an inline `<script>`: no `</script>`, no `<!--`, no U+2028/2029.
  static func scriptJson(_ value: Any) -> String {
    let data = (try? JSONSerialization.data(
      withJSONObject: value, options: [.sortedKeys, .withoutEscapingSlashes, .fragmentsAllowed]
    )) ?? Data("null".utf8)
    return String(decoding: data, as: UTF8.self)
      .replacingOccurrences(of: "<", with: "\\u003c")
      .replacingOccurrences(of: "\u{2028}", with: "\\u2028")
      .replacingOccurrences(of: "\u{2029}", with: "\\u2029")
  }

  private static let closingScript = try! NSRegularExpression(pattern: "</(script)", options: [.caseInsensitive])

  /// Keeps a script's text from closing its `<script>` element early.
  static func inlineScript(_ js: String) -> String {
    let range = NSRange(js.startIndex..., in: js)
    return closingScript
      .stringByReplacingMatches(in: js, range: range, withTemplate: "<\\\\/$1")
      .replacingOccurrences(of: "<!--", with: "<\\x21--")
  }

  /// The render() options: only the values that are set, so render() applies its defaults.
  static func renderConfig(_ options: SeatMap3DOptions) -> [String: AnyHashable] {
    var config: [String: AnyHashable] = ["publicKey": options.publicKey]
    if let event = options.event, !event.isEmpty { config["event"] = event }
    if let external = options.externalEvent, !external.isEmpty { config["externalEvent"] = external }
    // `book` is render()'s default.
    if options.mode == .view { config["mode"] = options.mode.code }
    if let venue = options.venue, !venue.isEmpty { config["venue"] = venue }
    if let layout = options.layout, !layout.isEmpty { config["layout"] = layout }
    if let lang = options.lang { config["lang"] = lang.code }
    if let theme = options.theme { config["theme"] = theme.code }
    if let accent = options.accent.flatMap(AccentColor.normalize) { config["accent"] = accent }
    if let maxSeats = options.maxSeats, maxSeats > 0 { config["maxSeats"] = maxSeats }
    if let url = options.widgetUrl?.absoluteString, !url.isEmpty { config["widgetUrl"] = url }
    if let title = options.title, !title.isEmpty { config["title"] = title }
    return config
  }

  /// The host page's HTML. Every widget callback is relayed to the app through the
  /// `bridgeChannel` script message handler as `{ source: 'seatmap3d-bridge', v: 1, type, payload }`;
  /// `hostReady` says the page can take commands.
  static func html(_ options: SeatMap3DOptions, script: String = embedScript) -> String {
    let config = scriptJson(renderConfig(options).mapValues { $0.base })
    let bridge = """
      (function () {
        var config = \(config);
        function post(type, payload) {
          var message = JSON.stringify({ source: '\(bridgeSource)', v: \(bridgeVersion), type: type, payload: payload === undefined ? null : payload });
          var handlers = window.webkit && window.webkit.messageHandlers;
          if (handlers && handlers.\(bridgeChannel)) handlers.\(bridgeChannel).postMessage(message);
        }
        var handle = null;
        try {
          handle = window.SeatMap3D.render(Object.assign({}, config, {
            container: document.getElementById('seatmap3d'),
            height: '100%',
            onReady: function (p) { post('ready', p); },
            onSelectionChange: function (p) { post('selectionChanged', p); },
            onCheckout: function (p) { post('checkout', p); },
            onHoldExpired: function () { post('holdExpired', null); },
            onError: function (p) { post('error', p); },
            onSeatView: function (p) { post('seatView', p); }
          }));
        } catch (e) {
          post('error', { code: 'invalid_options', message: String((e && e.message) || e) });
        }
        window.\(hostObject) = {
          setLang: function (lang) { if (handle) handle.setLang(lang); },
          setTheme: function (theme) { if (handle) handle.setTheme(theme); },
          clearSelection: function () { if (handle) handle.clearSelection(); }
        };
        post('hostReady', null);
      })();
      """

    return """
      <!DOCTYPE html>
      <html>
      <head>
      <meta charset="utf-8">
      <meta name="viewport" content="width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no, viewport-fit=cover">
      <style>
      html, body { margin: 0; padding: 0; height: 100%; overflow: hidden; background: transparent; -webkit-tap-highlight-color: transparent; }
      #seatmap3d { height: 100%; }
      </style>
      </head>
      <body>
      <div id="seatmap3d"></div>
      <script>\(inlineScript(script))</script>
      <script>\(inlineScript(bridge))</script>
      </body>
      </html>

      """
  }
}
