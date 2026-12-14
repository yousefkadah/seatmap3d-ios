import Foundation
import XCTest

@testable import SeatMap3D

func wire(_ type: String, _ payload: Any? = nil, _ extra: [String: Any] = [:]) -> String {
  var message: [String: Any] = ["source": "seatmap3d-bridge", "v": 1, "type": type, "payload": payload ?? NSNull()]
  message.merge(extra) { _, new in new }
  let data = try! JSONSerialization.data(withJSONObject: message, options: [.sortedKeys])
  return String(decoding: data, as: UTF8.self)
}

let seat: [String: Any] = [
  "id": "B3-12-7",
  "section": "B3",
  "sectionLabel": "Block 3",
  "row": 12,
  "number": 7,
  "rowLabel": "12",
  "seatLabel": "7",
  "tier": "premium",
  "tierLabel": "Premium",
  "price": 24900,
]

final class BridgeTests: XCTestCase {
  func testHostReadyAndHoldExpiredCarryNoPayload() {
    XCTAssertEqual(BridgeMessage(raw: wire("hostReady")), .hostReady)
    XCTAssertEqual(BridgeMessage(raw: wire("holdExpired")), .holdExpired)
  }

  func testReadyNamesTheEventAndTheLanguageTheWidgetShows() throws {
    guard case let .ready(ready)? = BridgeMessage(raw: wire("ready", [
      "eventId": "evt_1", "eventName": "Show", "venueName": "Hall", "lang": "hi",
    ])) else { return XCTFail("not ready") }
    XCTAssertEqual(ready.eventId, "evt_1")
    XCTAssertEqual(ready.eventName, "Show")
    XCTAssertEqual(ready.venueName, "Hall")
    XCTAssertEqual(ready.langCode, "hi")
    XCTAssertEqual(ready.lang, .hi)

    guard case let .ready(future)? = BridgeMessage(raw: wire("ready", ["eventId": "e", "lang": "de"])) else {
      return XCTFail("not ready")
    }
    XCTAssertNil(future.lang)
    XCTAssertEqual(future.langCode, "de")
    // A widget that does not send the mode, venue or layout sells seats.
    XCTAssertEqual(future.mode, .book)
    XCTAssertEqual(future.venueId, "")
    XCTAssertEqual(future.layoutId, "")
  }

  func testAViewOnlyVenueIsReadyWithoutAnEvent() throws {
    guard case let .ready(ready)? = BridgeMessage(raw: wire("ready", [
      "eventId": "", "eventName": "", "venueName": "Shoham Arts", "lang": "he", "mode": "view",
      "venueId": "ven_shoham_arts", "layoutId": "lay_main", "somethingNew": true,
    ])) else { return XCTFail("not ready") }
    XCTAssertEqual(ready, SeatMap3DReady(
      eventId: "", eventName: "", venueName: "Shoham Arts", langCode: "he", mode: .view,
      venueId: "ven_shoham_arts", layoutId: "lay_main"
    ))
    guard case let .ready(other)? = BridgeMessage(raw: wire("ready", ["eventId": "e", "lang": "en", "mode": "other"])) else {
      return XCTFail("not ready")
    }
    XCTAssertEqual(other.mode, .book)
    XCTAssertEqual(SeatMap3DMode.allCases.map(\.code), ["book", "view"])
  }

  func testSelectionAndCheckoutAreTypedWithPricesInMinorUnits() throws {
    let payload: [String: Any] = [
      "holdId": "hld_1", "seats": [seat], "total": 24900, "currency": "AED", "expiresAt": "2027-07-14T18:10:00Z",
    ]
    for type in ["selectionChanged", "checkout"] {
      let selection: SeatMap3DSelection
      switch BridgeMessage(raw: wire(type, payload)) {
      case let .selectionChanged(s)? where type == "selectionChanged": selection = s
      case let .checkout(s)? where type == "checkout": selection = s
      case let other: return XCTFail("\(type) parsed as \(String(describing: other))")
      }
      XCTAssertEqual(selection.holdId, "hld_1")
      XCTAssertEqual(selection.total, 24900)
      XCTAssertEqual(selection.currency, "AED")
      XCTAssertEqual(selection.expiresAt, Date(timeIntervalSince1970: 1_815_588_600))
      XCTAssertEqual(selection.seats, [SeatMap3DSeat(
        id: "B3-12-7", section: "B3", sectionLabel: "Block 3", row: 12, number: 7, rowLabel: "12",
        seatLabel: "7", tier: "premium", tierLabel: "Premium", price: 24900
      )])

      // Encodes back to the widget's wire format, with expiresAt as an ISO-8601 time.
      let encoded = try JSONSerialization.jsonObject(with: JSONEncoder().encode(selection)) as! NSDictionary
      var expected = payload
      expected["expiresAt"] = "2027-07-14T18:10:00.000Z"
      XCTAssertEqual(encoded, expected as NSDictionary)
    }
  }

  func testFractionalSecondsInExpiresAt() {
    guard case let .selectionChanged(selection)? = BridgeMessage(raw: wire("selectionChanged", [
      "holdId": "hld_1", "seats": [], "total": 0, "currency": "ILS", "expiresAt": "2027-07-14T18:10:00.250Z",
    ])) else { return XCTFail("not a selection") }
    XCTAssertEqual(selection.expiresAt, Date(timeIntervalSince1970: 1_815_588_600.25))
  }

  func testAnEmptySelectionHasNoHold() {
    guard case let .selectionChanged(selection)? = BridgeMessage(raw: wire("selectionChanged", [
      "holdId": NSNull(), "seats": [], "total": 0, "currency": "ILS", "expiresAt": NSNull(),
    ])) else { return XCTFail("not a selection") }
    XCTAssertNil(selection.holdId)
    XCTAssertTrue(selection.isEmpty)
    XCTAssertEqual(selection.total, 0)
    XCTAssertNil(selection.expiresAt)
  }

  func testAViewedSeatCarriesItsPrintedLabels() throws {
    guard case let .seatView(viewed)? = BridgeMessage(raw: wire("seatView", [
      "id": "hall-3-א", "section": "hall", "sectionLabel": "Hall", "row": 3, "number": 1,
      "rowLabel": "ג", "seatLabel": "א", "somethingNew": true,
    ])) else { return XCTFail("not a seat view") }
    XCTAssertEqual(viewed, SeatMap3DViewedSeat(
      id: "hall-3-א", section: "hall", sectionLabel: "Hall", row: 3, number: 1, rowLabel: "ג", seatLabel: "א"
    ))
    // Labels fall back to the numbers, and the section's label to its id.
    guard case let .seatView(plain)? = BridgeMessage(raw: wire("seatView", ["id": "B-12-7", "section": "B", "row": 12, "number": 7])) else {
      return XCTFail("not a seat view")
    }
    XCTAssertEqual(plain, SeatMap3DViewedSeat(
      id: "B-12-7", section: "B", sectionLabel: "B", row: 12, number: 7, rowLabel: "12", seatLabel: "7"
    ))
    // Encodes as the widget sends it, so it decodes back the same.
    XCTAssertEqual(try JSONDecoder().decode(SeatMap3DViewedSeat.self, from: JSONEncoder().encode(viewed)), viewed)
  }

  func testPayloadsAreNormalized() {
    guard case let .checkout(selection)? = BridgeMessage(raw: wire("checkout", [
      "holdId": "hld_2",
      "seats": [["id": "A-1-1", "row": 1, "number": 1, "price": 12000.4], ["nope": true], "x"],
      "total": "12000",
      "currency": "AED",
      "expiresAt": "not a date",
    ])) else { return XCTFail("not a checkout") }
    XCTAssertEqual(selection.seats, [SeatMap3DSeat(
      id: "A-1-1", section: "", sectionLabel: "", row: 1, number: 1, rowLabel: "1", seatLabel: "1",
      tier: "", tierLabel: "", price: 12000
    )])
    XCTAssertEqual(selection.total, 0)
    XCTAssertNil(selection.expiresAt)
  }

  func testErrorsCarryACodeAndAMessage() {
    XCTAssertEqual(
      BridgeMessage(raw: wire("error", ["code": "hold_failed", "message": "Seat taken"])),
      .error(SeatMap3DError(code: "hold_failed", message: "Seat taken"))
    )
    XCTAssertEqual(BridgeMessage(raw: wire("error", [:])), .error(SeatMap3DError(code: "unknown", message: "")))
  }

  func testAnythingElseIsIgnored() {
    for raw in [
      "not json",
      "\"string\"",
      "null",
      "{\"type\":\"checkout\",\"payload\":{}}",
      wire("checkout", [:], ["source": "seatmap3d"]),
      wire("checkout", [:], ["v": 2]),
      wire("somethingNew", [:]),
      wire("checkout"),
      wire("ready", "he"),
      wire("error"),
      wire("seatView"),
      wire("seatView", ["row": 1, "number": 1]),
    ] {
      XCTAssertNil(BridgeMessage(raw: raw), raw)
    }
  }

  func testModelsDecodeWithJSONDecoder() throws {
    let json = Data(#"{"holdId":"hld_9","seats":[{"id":"C-2-3","row":2,"number":3,"price":9900}],"total":9900,"currency":"ILS","expiresAt":"2027-01-01T00:00:00Z"}"#.utf8)
    let selection = try JSONDecoder().decode(SeatMap3DSelection.self, from: json)
    XCTAssertEqual(selection.holdId, "hld_9")
    XCTAssertEqual(selection.seats.first?.rowLabel, "2")
    XCTAssertEqual(selection.seats.first?.price, 9900)
    XCTAssertNotNil(selection.expiresAt)
    let ready = try JSONDecoder().decode(SeatMap3DReady.self, from: Data(#"{"eventId":"e","lang":"ar"}"#.utf8))
    XCTAssertEqual(ready.lang, .ar)
    XCTAssertTrue(ready.lang!.isRTL)
    XCTAssertEqual(ready.mode, .book)
    let venue = try JSONDecoder().decode(
      SeatMap3DReady.self,
      from: Data(#"{"eventId":"","eventName":"","venueName":"Hall","lang":"he","mode":"view","venueId":"ven_1","layoutId":"lay_1"}"#.utf8)
    )
    XCTAssertEqual(venue.mode, .view)
    XCTAssertEqual(venue.venueId, "ven_1")
    // Encodes as the widget sends it, so it decodes back the same.
    XCTAssertEqual(try JSONDecoder().decode(SeatMap3DReady.self, from: JSONEncoder().encode(venue)), venue)
  }

  @MainActor
  func testCommandScriptsDoNothingWithoutTheHostPage() {
    XCTAssertEqual(HostCommand.setLang(.en), #"window.SeatMap3DHost&&window.SeatMap3DHost.setLang("en");true;"#)
    XCTAssertEqual(HostCommand.setTheme(.dark), #"window.SeatMap3DHost&&window.SeatMap3DHost.setTheme("dark");true;"#)
    XCTAssertEqual(HostCommand.clearSelection(), "window.SeatMap3DHost&&window.SeatMap3DHost.clearSelection();true;")
  }

  @MainActor
  func testTheControllerQueuesTheLatestCallOfEachKindUntilThePageIsReady() {
    let controller = SeatMap3DController()
    XCTAssertFalse(controller.isAttached)
    controller.setLang(.he)
    controller.setTheme(.dark)
    controller.setLang(.en)
    var ran: [String] = []
    controller.attach { ran.append($0) }
    XCTAssertTrue(controller.isAttached)
    XCTAssertEqual(ran, [HostCommand.setTheme(.dark), HostCommand.setLang(.en)])
    controller.clearSelection()
    XCTAssertEqual(ran.last, HostCommand.clearSelection())
    XCTAssertEqual(controller.shownLang, .en)

    // A new page forgets the old one and anything waiting for it.
    controller.reset(lang: .ar)
    XCTAssertFalse(controller.isAttached)
    XCTAssertEqual(controller.shownLang, .ar)
    controller.clearSelection()
    ran = []
    controller.reset()
    controller.attach { ran.append($0) }
    XCTAssertEqual(ran, [])
  }

  @MainActor
  func testANewControllerTakesOverWhatTheOldOneShowed() {
    let old = SeatMap3DController()
    old.attach { _ in }
    old.setTheme(.light)
    let new = SeatMap3DController()
    new.takeOver(from: old)
    XCTAssertEqual(new.shownTheme, .light)
    XCTAssertFalse(old.isAttached)
    XCTAssertFalse(new.isAttached)
  }
}
