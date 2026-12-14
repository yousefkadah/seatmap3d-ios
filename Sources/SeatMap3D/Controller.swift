import Foundation

/// Switches the language or theme of a SeatMap3D view, or clears the buyer's selection, without
/// loading it again.
///
/// ```swift
/// @State private var seats = SeatMap3DController()
///
/// SeatMap3DView(publicKey: ..., externalEvent: ..., origin: ..., controller: seats)
/// seats.setLang(.en)
/// ```
///
/// Calls made before the widget has loaded are delivered once it is ready; only the latest call of
/// each kind is kept.
@MainActor
public final class SeatMap3DController {
  private var run: ((String) -> Void)?
  private var pending: [(kind: String, script: String)] = []
  /// The language and theme the widget shows, or was last told to show.
  var shownLang: SeatMap3DLang?
  var shownTheme: SeatMap3DTheme?

  nonisolated public init() {}

  /// Whether the widget's page is loaded, so calls run right away.
  public var isAttached: Bool { run != nil }

  public func setLang(_ lang: SeatMap3DLang) {
    shownLang = lang
    send("setLang", HostCommand.setLang(lang))
  }

  public func setTheme(_ theme: SeatMap3DTheme) {
    shownTheme = theme
    send("setTheme", HostCommand.setTheme(theme))
  }

  public func clearSelection() {
    send("clearSelection", HostCommand.clearSelection())
  }

  private func send(_ kind: String, _ script: String) {
    if let run {
      run(script)
      return
    }
    pending.removeAll { $0.kind == kind }
    pending.append((kind, script))
  }

  /// The page is ready: run what is waiting, then run calls as they come.
  func attach(_ run: @escaping (String) -> Void) {
    self.run = run
    let queued = pending
    pending = []
    for item in queued { run(item.script) }
  }

  /// A new page is loading (or the view is gone): forget the old page and what waited for it.
  func reset(lang: SeatMap3DLang? = nil, theme: SeatMap3DTheme? = nil) {
    run = nil
    pending = []
    shownLang = lang
    shownTheme = theme
  }

  /// This controller replaces `previous` on a view.
  func takeOver(from previous: SeatMap3DController) {
    reset(lang: previous.shownLang, theme: previous.shownTheme)
    previous.reset()
  }
}
