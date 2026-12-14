import Foundation

/// The widget's languages.
public enum SeatMap3DLang: String, Codable, CaseIterable, Sendable {
  case he, en, ar, ru, fr, hi

  /// The code the widget uses, such as `he`.
  public var code: String { rawValue }

  /// Whether the language is written right to left (Hebrew, Arabic).
  public var isRTL: Bool { self == .he || self == .ar }

  /// The language for `code`, or nil if the widget reports one this version doesn't know.
  public init?(code: String?) {
    guard let code, let lang = SeatMap3DLang(rawValue: code) else { return nil }
    self = lang
  }
}

/// The widget's color theme. `auto` follows the buyer's device and is the widget's default.
public enum SeatMap3DTheme: String, Codable, CaseIterable, Sendable {
  case auto, light, dark

  public var code: String { rawValue }
}

/// What the widget is for.
public enum SeatMap3DMode: String, Codable, CaseIterable, Sendable {
  /// The default: buyers pick seats, the widget holds them and hands the hold to your checkout.
  case book
  /// Visitors look around the hall and see the view from any seat, with no prices, no availability
  /// and no booking. The widget holds nothing, so the selection, checkout and hold-expired
  /// callbacks never run.
  case view

  /// The code the widget uses: `book` or `view`.
  public var code: String { rawValue }
}

/// A seat in the buyer's selection.
public struct SeatMap3DSeat: Codable, Hashable, Identifiable, Sendable {
  public var id: String
  public var section: String
  public var sectionLabel: String
  public var row: Int
  public var number: Int
  /// The row as the venue's chart and the ticket print it (`12`, or `א` for a lettered row).
  public var rowLabel: String
  /// The seat as printed (`7`, or `A1` for a named seat or wheelchair place).
  public var seatLabel: String
  public var tier: String
  public var tierLabel: String
  /// Integer price in the minor unit of the event's currency (agorot for ILS, fils for AED).
  public var price: Int

  public init(
    id: String, section: String, sectionLabel: String, row: Int, number: Int, rowLabel: String,
    seatLabel: String, tier: String, tierLabel: String, price: Int
  ) {
    self.id = id
    self.section = section
    self.sectionLabel = sectionLabel
    self.row = row
    self.number = number
    self.rowLabel = rowLabel
    self.seatLabel = seatLabel
    self.tier = tier
    self.tierLabel = tierLabel
    self.price = price
  }

  /// Reads a seat from the widget, or returns nil if it has no id.
  init?(json: JSONValue?) {
    guard case let .object(o)? = json, case let .string(id)? = o["id"] else { return nil }
    self.init(
      id: id,
      section: o["section"].string(),
      sectionLabel: o["sectionLabel"].string(fallback: o["section"].string()),
      row: o["row"].int,
      number: o["number"].int,
      rowLabel: o["rowLabel"].string(fallback: o["row"].string()),
      seatLabel: o["seatLabel"].string(fallback: o["number"].string()),
      tier: o["tier"].string(),
      tierLabel: o["tierLabel"].string(fallback: o["tier"].string()),
      price: o["price"].int
    )
  }

  public init(from decoder: Decoder) throws {
    guard let seat = SeatMap3DSeat(json: try JSONValue(from: decoder)) else {
      throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Not a seat"))
    }
    self = seat
  }
}

/// View mode: the seat whose view a visitor opened. Nothing is held or booked.
public struct SeatMap3DViewedSeat: Codable, Hashable, Identifiable, Sendable {
  public var id: String
  public var section: String
  public var sectionLabel: String
  public var row: Int
  public var number: Int
  /// The row as the venue's chart prints it (`12`, or `א` for a lettered row).
  public var rowLabel: String
  /// The seat as printed (`7`, or `A1` for a named seat or wheelchair place).
  public var seatLabel: String

  public init(
    id: String, section: String, sectionLabel: String, row: Int, number: Int, rowLabel: String, seatLabel: String
  ) {
    self.id = id
    self.section = section
    self.sectionLabel = sectionLabel
    self.row = row
    self.number = number
    self.rowLabel = rowLabel
    self.seatLabel = seatLabel
  }

  /// Reads a viewed seat from the widget, or returns nil if it has no id.
  init?(json: JSONValue?) {
    guard case let .object(o)? = json, case let .string(id)? = o["id"] else { return nil }
    self.init(
      id: id,
      section: o["section"].string(),
      sectionLabel: o["sectionLabel"].string(fallback: o["section"].string()),
      row: o["row"].int,
      number: o["number"].int,
      rowLabel: o["rowLabel"].string(fallback: o["row"].string()),
      seatLabel: o["seatLabel"].string(fallback: o["number"].string())
    )
  }

  public init(from decoder: Decoder) throws {
    guard let seat = SeatMap3DViewedSeat(json: try JSONValue(from: decoder)) else {
      throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Not a seat"))
    }
    self = seat
  }
}

/// The buyer's selection, sent on every change and when the buyer presses "Continue".
public struct SeatMap3DSelection: Codable, Hashable, Sendable {
  /// The hold that reserves these seats, or nil when nothing is selected. On checkout, send only
  /// this to your server, which verifies and books the hold with your secret key.
  public var holdId: String?
  public var seats: [SeatMap3DSeat]
  /// Sum of the seat prices, as an integer in the minor unit of `currency`.
  public var total: Int
  /// ISO 4217 code of the event's currency, such as `ILS` or `AED`.
  public var currency: String
  /// When the hold expires, or nil.
  public var expiresAt: Date?

  public var isEmpty: Bool { seats.isEmpty }

  public init(holdId: String?, seats: [SeatMap3DSeat], total: Int, currency: String, expiresAt: Date?) {
    self.holdId = holdId
    self.seats = seats
    self.total = total
    self.currency = currency
    self.expiresAt = expiresAt
  }

  /// Reads a selection from the widget, or returns nil if `json` isn't one.
  init?(json: JSONValue?) {
    guard case let .object(o)? = json else { return nil }
    var seats: [SeatMap3DSeat] = []
    if case let .array(items)? = o["seats"] { seats = items.compactMap { SeatMap3DSeat(json: $0) } }
    self.init(
      holdId: o["holdId"].nonEmptyString,
      seats: seats,
      total: o["total"].int,
      currency: o["currency"].string(),
      expiresAt: o["expiresAt"].nonEmptyString.flatMap(ISO8601.parse)
    )
  }

  enum CodingKeys: String, CodingKey { case holdId, seats, total, currency, expiresAt }

  public init(from decoder: Decoder) throws {
    guard let selection = SeatMap3DSelection(json: try JSONValue(from: decoder)) else {
      throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Not a selection"))
    }
    self = selection
  }

  /// Encodes as the widget sends it: `expiresAt` is an ISO-8601 time, whatever the encoder's
  /// date strategy.
  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(holdId, forKey: .holdId)
    try c.encode(seats, forKey: .seats)
    try c.encode(total, forKey: .total)
    try c.encode(currency, forKey: .currency)
    try c.encode(expiresAt.map(ISO8601.format), forKey: .expiresAt)
  }
}

/// The widget loaded the event, or in view mode the venue.
public struct SeatMap3DReady: Codable, Hashable, Sendable {
  /// The event's id; empty in view mode when a venue is shown without an event.
  public var eventId: String
  /// The event's name; empty in view mode when a venue is shown without an event.
  public var eventName: String
  public var venueName: String
  /// The language the widget shows, as its code.
  public var langCode: String
  /// The mode the widget runs in, as the app asked.
  public var mode: SeatMap3DMode
  /// The venue shown (`ven_...`).
  public var venueId: String
  /// The venue's layout shown (`lay_...`).
  public var layoutId: String

  /// The language the widget shows, or nil for a code this version doesn't know.
  public var lang: SeatMap3DLang? { SeatMap3DLang(code: langCode) }

  public init(
    eventId: String, eventName: String, venueName: String, langCode: String, mode: SeatMap3DMode = .book,
    venueId: String = "", layoutId: String = ""
  ) {
    self.eventId = eventId
    self.eventName = eventName
    self.venueName = venueName
    self.langCode = langCode
    self.mode = mode
    self.venueId = venueId
    self.layoutId = layoutId
  }

  init?(json: JSONValue?) {
    guard case let .object(o)? = json else { return nil }
    self.init(
      eventId: o["eventId"].string(),
      eventName: o["eventName"].string(),
      venueName: o["venueName"].string(),
      langCode: o["lang"].string(),
      // A widget that does not report a mode sells seats.
      mode: SeatMap3DMode(rawValue: o["mode"].string()) ?? .book,
      venueId: o["venueId"].string(),
      layoutId: o["layoutId"].string()
    )
  }

  enum CodingKeys: String, CodingKey {
    case eventId, eventName, venueName
    case langCode = "lang"
    case mode, venueId, layoutId
  }

  public init(from decoder: Decoder) throws {
    guard let ready = SeatMap3DReady(json: try JSONValue(from: decoder)) else {
      throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Not a ready payload"))
    }
    self = ready
  }
}

/// Something went wrong, such as `invalid_options` (no key, no event, a venue without view mode, or
/// a bad origin).
public struct SeatMap3DError: Error, LocalizedError, Codable, Hashable, Sendable {
  public var code: String
  public var message: String

  public init(code: String, message: String) {
    self.code = code
    self.message = message
  }

  init?(json: JSONValue?) {
    guard case let .object(o)? = json else { return nil }
    self.init(code: o["code"].string(fallback: "unknown"), message: o["message"].string())
  }

  public init(from decoder: Decoder) throws {
    guard let error = SeatMap3DError(json: try JSONValue(from: decoder)) else {
      throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Not an error payload"))
    }
    self = error
  }

  public var errorDescription: String? { message }

  /// The code for options the SDK cannot load: no key, no event, or an origin that isn't one.
  public static let invalidOptions = "invalid_options"
}

extension SeatMap3DSeat: CustomStringConvertible {
  public var description: String { "SeatMap3DSeat(\(sectionLabel), row \(rowLabel), seat \(seatLabel), \(price))" }
}

extension SeatMap3DSelection: CustomStringConvertible {
  public var description: String {
    "SeatMap3DSelection(hold: \(holdId ?? "nil"), \(seats.count) seats, \(total) \(currency))"
  }
}

// MARK: - Lenient JSON

/// A JSON value as the widget sent it. The models read it leniently, as the other SDKs do:
/// numbers where strings are expected become strings, prices are rounded to integers, and a
/// missing label falls back to the value it labels.
enum JSONValue: Decodable, Equatable, Sendable {
  case string(String)
  case number(Double)
  case bool(Bool)
  case null
  case array([JSONValue])
  case object([String: JSONValue])

  init(from decoder: Decoder) throws {
    let c = try decoder.singleValueContainer()
    if c.decodeNil() {
      self = .null
    } else if let value = try? c.decode(Bool.self) {
      self = .bool(value)
    } else if let value = try? c.decode(Double.self) {
      self = .number(value)
    } else if let value = try? c.decode(String.self) {
      self = .string(value)
    } else if let value = try? c.decode([JSONValue].self) {
      self = .array(value)
    } else {
      self = .object(try c.decode([String: JSONValue].self))
    }
  }

  /// Parses `raw`, or returns nil if it isn't JSON.
  static func parse(_ raw: String) -> JSONValue? {
    guard let data = raw.data(using: .utf8) else { return nil }
    return try? JSONDecoder().decode(JSONValue.self, from: data)
  }
}

extension Optional where Wrapped == JSONValue {
  /// A string, a number written out (`12`), or `fallback`.
  func string(fallback: String = "") -> String {
    switch self {
    case let .string(s)?: return s
    case let .number(n)?:
      if n.rounded() == n, abs(n) < 1e15 { return String(Int64(n)) }
      return String(n)
    default: return fallback
    }
  }

  /// A finite number rounded to an integer, else 0.
  var int: Int {
    guard case let .number(n)? = self, n.isFinite, abs(n) < 9e18 else { return 0 }
    return Int(n.rounded())
  }

  var nonEmptyString: String? {
    guard case let .string(s)? = self, !s.isEmpty else { return nil }
    return s
  }
}

enum ISO8601 {
  static func parse(_ value: String) -> Date? {
    let withFraction = ISO8601DateFormatter()
    withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    if let date = withFraction.date(from: value) { return date }
    return ISO8601DateFormatter().date(from: value)
  }

  /// `2027-07-14T18:10:00.000Z`, as JavaScript's `toISOString()` writes it.
  static func format(_ date: Date) -> String {
    let formatter = ISO8601DateFormatter()
    formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return formatter.string(from: date)
  }
}
