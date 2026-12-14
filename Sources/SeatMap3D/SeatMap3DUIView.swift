#if canImport(UIKit) && canImport(WebKit)
import UIKit
import UIKit.UIGestureRecognizerSubclass
import WebKit

/// The SeatMap3D seat picker in a `WKWebView`, for UIKit apps. SwiftUI apps use `SeatMap3DView`.
///
/// The widget runs as a page of `options.origin`, one of the origins registered for your site, so
/// the SeatMap3D API accepts your publishable key exactly as on your website. When the buyer
/// presses "Continue", `onCheckout` gets the selection: send its `holdId` to your server, which
/// verifies and books the hold with your secret key.
///
/// ```swift
/// let seatMap = SeatMap3DUIView(
///   publicKey: "pk_live_...",
///   externalEvent: show.id,
///   origin: URL(string: "https://tickets.example.com")!
/// )
/// seatMap.onCheckout = { selection in startCheckout(holdId: selection.holdId) }
/// ```
///
/// With `mode: .view` it only shows the hall, with no booking: visitors look around and see the
/// view from any seat. Give `event` or `externalEvent` for an event's hall, or `venue` for a venue
/// from the SeatMap3D library.
///
/// - Changing `publicKey`, `event`, `externalEvent`, `mode`, `venue`, `layout`, `origin`, `accent`,
///   `widgetUrl`, `maxSeats` or `title` in `options` loads the widget again.
/// - Changing `lang` or `theme` switches in place.
/// - Without constraints of its own, the view is 640 points tall.
@MainActor
public final class SeatMap3DUIView: UIView {
  /// What the view shows. Nil shows nothing.
  public var options: SeatMap3DOptions? {
    didSet { optionsDidChange(from: oldValue) }
  }

  /// Switches language or theme, or clears the selection, from your code.
  public var controller: SeatMap3DController? {
    didSet { controllerDidChange(from: oldValue) }
  }

  /// The widget loaded the event.
  public var onReady: ((SeatMap3DReady) -> Void)?
  /// The selection changed (seats added or removed, or the hold renewed).
  public var onSelectionChange: ((SeatMap3DSelection) -> Void)?
  /// The buyer pressed "Continue". Send `selection.holdId` to your server.
  public var onCheckout: ((SeatMap3DSelection) -> Void)?
  /// The hold ran out and the seats were released.
  public var onHoldExpired: (() -> Void)?
  /// Something went wrong. An invalid `origin`, a missing key or event, or a `venue` without
  /// `mode: .view`, is `invalid_options`.
  public var onError: ((SeatMap3DError) -> Void)?
  /// The buyer tapped a link in the widget (venue sources, map attribution). The web view stays
  /// on the seat map. Without a handler the link opens in the system browser.
  public var onExternalLink: ((URL) -> Void)?
  /// View mode: a visitor opened the view from a seat (from the list, the row strip or the 3D
  /// map). Never runs in book mode.
  public var onSeatView: ((SeatMap3DViewedSeat) -> Void)?

  /// Whether Safari's Web Inspector can inspect the widget (iOS 16.4 and later). Off by default.
  public var isInspectable: Bool = false {
    didSet {
      if #available(iOS 16.4, *) { webView.isInspectable = isInspectable }
    }
  }

  let webView: WKWebView
  private let delegate: WebViewDelegate
  private let ownController = SeatMap3DController()
  private var activeController: SeatMap3DController { controller ?? ownController }
  /// The normalized origin of the loaded page, or nil when nothing valid is loaded.
  private(set) var pageOrigin: String?
  private var hostReady = false

  public init(options: SeatMap3DOptions? = nil, controller: SeatMap3DController? = nil) {
    let delegate = WebViewDelegate()
    let configuration = WKWebViewConfiguration()
    configuration.userContentController.add(delegate, name: HostPage.bridgeChannel)
    configuration.allowsInlineMediaPlayback = true
    self.delegate = delegate
    webView = WKWebView(frame: .zero, configuration: configuration)
    self.options = options
    self.controller = controller
    super.init(frame: .zero)
    setUp()
    if options != nil { load() }
  }

  /// A view for `publicKey` and an event (or, in view mode, a venue), running as a page of `origin`.
  public convenience init(
    publicKey: String,
    event: String? = nil,
    externalEvent: String? = nil,
    mode: SeatMap3DMode = .book,
    venue: String? = nil,
    layout: String? = nil,
    origin: URL,
    lang: SeatMap3DLang? = nil,
    theme: SeatMap3DTheme? = nil,
    accent: UIColor? = nil,
    maxSeats: Int? = nil,
    widgetUrl: URL? = nil,
    title: String? = nil,
    controller: SeatMap3DController? = nil
  ) {
    self.init(
      options: SeatMap3DOptions(
        publicKey: publicKey, event: event, externalEvent: externalEvent, mode: mode, venue: venue,
        layout: layout, origin: origin, lang: lang, theme: theme, accent: accent.flatMap(AccentColor.hex),
        maxSeats: maxSeats, widgetUrl: widgetUrl, title: title
      ),
      controller: controller
    )
  }

  /// Your brand color for the widget (alpha is dropped). It overrides the color set in the
  /// dashboard; nil uses the dashboard color. Changing it loads the widget again.
  public var accent: UIColor? {
    get { options?.accent.flatMap(Self.color(hex:)) }
    set { options?.accent = newValue.flatMap(AccentColor.hex) }
  }

  private static func color(hex: String) -> UIColor? {
    guard let hex = AccentColor.normalize(hex), let rgb = Int(hex.dropFirst(), radix: 16) else { return nil }
    return UIColor(
      red: CGFloat((rgb >> 16) & 0xff) / 255, green: CGFloat((rgb >> 8) & 0xff) / 255,
      blue: CGFloat(rgb & 0xff) / 255, alpha: 1
    )
  }

  /// For storyboards: set `options` afterwards.
  public required init?(coder: NSCoder) {
    let delegate = WebViewDelegate()
    let configuration = WKWebViewConfiguration()
    configuration.userContentController.add(delegate, name: HostPage.bridgeChannel)
    configuration.allowsInlineMediaPlayback = true
    self.delegate = delegate
    webView = WKWebView(frame: .zero, configuration: configuration)
    super.init(coder: coder)
    setUp()
  }

  private func setUp() {
    delegate.owner = self
    webView.navigationDelegate = delegate
    webView.uiDelegate = delegate
    // Transparent, so the page's rounded corners show the app behind them.
    webView.isOpaque = false
    webView.backgroundColor = .clear
    webView.scrollView.backgroundColor = .clear
    webView.scrollView.isScrollEnabled = false
    webView.scrollView.bounces = false
    webView.scrollView.contentInsetAdjustmentBehavior = .never
    webView.frame = bounds
    webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    addSubview(webView)
    // Fill the space the layout offers; 640 points tall where nothing limits the height.
    setContentHuggingPriority(.defaultLow, for: .vertical)
    setContentHuggingPriority(.defaultLow, for: .horizontal)
    setContentCompressionResistancePriority(.defaultLow, for: .vertical)
    // The 3D view takes every gesture that starts on it, even inside a scroll view.
    addGestureRecognizer(TouchClaim())
  }

  override public var intrinsicContentSize: CGSize {
    CGSize(width: UIView.noIntrinsicMetric, height: 640)
  }

  // MARK: Loading

  private func optionsDidChange(from old: SeatMap3DOptions?) {
    guard let options else {
      unload()
      return
    }
    guard let old, !options.needsReload(from: old) else {
      load()
      return
    }
    // The same page: switch the language and theme in place when they change.
    if options.lang != old.lang, let lang = options.lang, lang != activeController.shownLang {
      activeController.setLang(lang)
    }
    if options.theme != old.theme, let theme = options.theme, theme != activeController.shownTheme {
      activeController.setTheme(theme)
    }
  }

  private func controllerDidChange(from old: SeatMap3DController?) {
    let previous = old ?? ownController
    guard previous !== activeController else { return }
    activeController.takeOver(from: previous)
    if hostReady { activeController.attach(runScript) }
  }

  private func load(lang: SeatMap3DLang? = nil, theme: SeatMap3DTheme? = nil) {
    guard var options else { return unload() }
    hostReady = false
    if let lang { options.lang = lang }
    if let theme { options.theme = theme }
    // A new page starts with these lang and theme; commands for the old one are moot.
    activeController.reset(lang: options.lang, theme: options.theme)
    accessibilityLabel = options.title
    switch options.validate() {
    case let .failure(error):
      pageOrigin = nil
      webView.isHidden = true
      webView.loadHTMLString("", baseURL: nil)
      DispatchQueue.main.async { [weak self] in
        guard let self else { return }
        if let onError = self.onError { onError(error) } else { print(error.message) }
      }
    case let .success(origin):
      pageOrigin = origin
      webView.isHidden = false
      webView.loadHTMLString(HostPage.html(options), baseURL: HostPage.baseURL(for: origin))
    }
  }

  private func unload() {
    hostReady = false
    pageOrigin = nil
    activeController.reset()
    webView.loadHTMLString("", baseURL: nil)
  }

  /// The view is going away (SwiftUI dismantled it): stop the page and detach the controller.
  func tearDown() {
    webView.stopLoading()
    activeController.reset()
    hostReady = false
  }

  private func runScript(_ script: String) {
    webView.evaluateJavaScript(script, completionHandler: nil)
  }

  // MARK: Bridge

  fileprivate func receive(_ raw: String, frame: WKFrameInfo, from webView: WKWebView?) {
    // Only the host page itself may talk to the app: not the widget iframe, nor anything it loads.
    guard webView === self.webView, frame.isMainFrame, let pageOrigin,
          WebViewDelegate.origin(of: frame.securityOrigin) == pageOrigin,
          let message = BridgeMessage(raw: raw)
    else { return }
    switch message {
    case .hostReady:
      hostReady = true
      activeController.attach { [weak self] script in self?.runScript(script) }
    case let .ready(ready):
      activeController.shownLang = ready.lang ?? activeController.shownLang
      onReady?(ready)
    case let .selectionChanged(selection):
      onSelectionChange?(selection)
    case let .checkout(selection):
      onCheckout?(selection)
    case .holdExpired:
      onHoldExpired?()
    case let .error(error):
      onError?(error)
    case let .seatView(seat):
      onSeatView?(seat)
    }
  }

  fileprivate func shouldLoad(_ action: WKNavigationAction) -> Bool {
    guard let origin = pageOrigin else { return true }
    // Frames inside the page (the widget iframe) load freely; the page itself stays put.
    if let frame = action.targetFrame, !frame.isMainFrame { return true }
    let url = action.request.url?.absoluteString ?? ""
    let widgetUrl = options?.widgetUrl?.absoluteString ?? defaultWidgetUrl
    if action.targetFrame != nil, HostPage.isAllowedNavigation(url, origin: origin, widgetUrl: widgetUrl) {
      return true
    }
    if let url = action.request.url { openExternally(url) }
    return false
  }

  fileprivate func openExternally(_ url: URL) {
    guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return }
    if let onExternalLink {
      onExternalLink(url)
    } else {
      UIApplication.shared.open(url)
    }
  }

  fileprivate func webContentProcessDidTerminate() {
    // iOS ended the web content process (memory pressure): load the page again, showing the
    // language and theme the widget showed.
    guard options != nil else { return }
    load(lang: activeController.shownLang, theme: activeController.shownTheme)
  }
}

/// The web view's delegates and script message handler. A separate object, so the view's own API
/// stays small, and held weakly by it, so `WKUserContentController` does not keep the view alive.
@MainActor
private final class WebViewDelegate: NSObject, WKNavigationDelegate, WKUIDelegate, WKScriptMessageHandler {
  weak var owner: SeatMap3DUIView?

  /// `scheme://host[:port]` of a frame, as `HostPage.normalizeOrigin` writes it.
  static func origin(of origin: WKSecurityOrigin) -> String {
    var host = origin.host.lowercased()
    if host.contains(":") && !host.hasPrefix("[") { host = "[\(host)]" }
    let scheme = origin.protocol.lowercased()
    let isDefault = origin.port == 0 || (scheme == "https" && origin.port == 443) || (scheme == "http" && origin.port == 80)
    return "\(scheme)://\(host)\(isDefault ? "" : ":\(origin.port)")"
  }

  func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
    guard let raw = message.body as? String else { return }
    owner?.receive(raw, frame: message.frameInfo, from: message.webView)
  }

  func webView(
    _ webView: WKWebView,
    decidePolicyFor navigationAction: WKNavigationAction,
    decisionHandler: @escaping @MainActor (WKNavigationActionPolicy) -> Void
  ) {
    decisionHandler(owner?.shouldLoad(navigationAction) ?? false ? .allow : .cancel)
  }

  /// Links that open a new window (`target="_blank"`, `window.open`).
  func webView(
    _ webView: WKWebView,
    createWebViewWith configuration: WKWebViewConfiguration,
    for navigationAction: WKNavigationAction,
    windowFeatures: WKWindowFeatures
  ) -> WKWebView? {
    if let url = navigationAction.request.url { owner?.openExternally(url) }
    return nil
  }

  func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
    owner?.webContentProcessDidTerminate()
  }
}

/// Holds every touch sequence that starts on the map, so an enclosing scroll view does not take a
/// drag that should rotate or zoom the 3D view. It only watches: the web view still gets every touch.
private final class TouchClaim: UIGestureRecognizer, UIGestureRecognizerDelegate {
  init() {
    super.init(target: nil, action: nil)
    cancelsTouchesInView = false
    delaysTouchesBegan = false
    delaysTouchesEnded = false
    delegate = self
  }

  override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
    if state == .possible { state = .began }
  }

  override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
    if state == .began || state == .changed { state = .changed }
  }

  override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
    let active = event.allTouches?.filter { $0.phase != .ended && $0.phase != .cancelled } ?? []
    if active.isEmpty { state = .ended }
  }

  override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
    state = .cancelled
  }

  func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
    true
  }

  /// Scroll views around the map wait until the touch sequence on it ends.
  func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
    guard let scrollView = other.view as? UIScrollView, let view = gesture.view else { return false }
    return view.isDescendant(of: scrollView)
  }
}
#endif
