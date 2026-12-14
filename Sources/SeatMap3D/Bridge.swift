// Messages between the host page and the app. The page relays the embed's callbacks, so the
// payloads are the embed protocol's (packages/embed/src/protocol.ts); they are checked and
// normalized here because they cross the bridge as strings.
import Foundation

/// A message from the host page.
enum BridgeMessage: Equatable {
  /// The host page ran its script and accepts commands.
  case hostReady
  case ready(SeatMap3DReady)
  case selectionChanged(SeatMap3DSelection)
  case checkout(SeatMap3DSelection)
  case holdExpired
  case error(SeatMap3DError)
  /// View mode: a visitor opened the view from a seat.
  case seatView(SeatMap3DViewedSeat)

  /// Reads a message the host page posted, or returns nil for anything else (malformed JSON,
  /// another source, unknown types). Prices stay integers in the currency's minor unit.
  init?(raw: String) {
    guard case let .object(json)? = JSONValue.parse(raw),
          json["source"] == .string(HostPage.bridgeSource),
          json["v"] == .number(Double(HostPage.bridgeVersion)),
          case let .string(type)? = json["type"]
    else { return nil }
    let payload = json["payload"]
    switch type {
    case "hostReady": self = .hostReady
    case "holdExpired": self = .holdExpired
    case "ready":
      guard let ready = SeatMap3DReady(json: payload) else { return nil }
      self = .ready(ready)
    case "selectionChanged":
      guard let selection = SeatMap3DSelection(json: payload) else { return nil }
      self = .selectionChanged(selection)
    case "checkout":
      guard let selection = SeatMap3DSelection(json: payload) else { return nil }
      self = .checkout(selection)
    case "error":
      guard let error = SeatMap3DError(json: payload) else { return nil }
      self = .error(error)
    case "seatView":
      guard let seat = SeatMap3DViewedSeat(json: payload) else { return nil }
      self = .seatView(seat)
    default:
      return nil
    }
  }
}

/// The JavaScript that runs commands on the host page. Each does nothing if the page isn't there.
enum HostCommand {
  static func script(_ method: String, _ argument: String? = nil) -> String {
    let arg = argument.map { HostPage.scriptJson($0) } ?? ""
    return "window.\(HostPage.hostObject)&&window.\(HostPage.hostObject).\(method)(\(arg));true;"
  }

  static func setLang(_ lang: SeatMap3DLang) -> String { script("setLang", lang.code) }
  static func setTheme(_ theme: SeatMap3DTheme) -> String { script("setTheme", theme.code) }
  static func clearSelection() -> String { script("clearSelection") }
}
