import CoreGraphics
import Foundation
import XCTest

@testable import SeatMap3D

private let widget = "https://widget.test/"
private let origin = URL(string: "https://tickets.example.com")!
private let options = SeatMap3DOptions(
  publicKey: "pk_test_1", externalEvent: "show-1", origin: origin, widgetUrl: URL(string: widget)
)

private func scripts(of html: String) -> [String] {
  let regex = try! NSRegularExpression(pattern: "<script>([\\s\\S]*?)</script>")
  return regex.matches(in: html, range: NSRange(html.startIndex..., in: html)).map {
    String(html[Range($0.range(at: 1), in: html)!])
  }
}

final class HostPageTests: XCTestCase {
  func testTheGeneratedEmbedScriptIsTheIIFEBuildAndNamesItsDefaultWidgetURL() {
    XCTAssertTrue(embedScript.hasPrefix("var SeatMap3D="))
    XCTAssertTrue(defaultWidgetUrl.hasPrefix("https://"))
  }

  func testThePageHasTheEmbedScriptThenTheBridgeToTheScriptMessageHandler() {
    let html = HostPage.html(options)
    XCTAssertTrue(html.hasPrefix("<!DOCTYPE html>"))
    XCTAssertTrue(html.hasSuffix("</html>\n"))
    let s = scripts(of: html)
    XCTAssertEqual(s.count, 2)
    XCTAssertEqual(s[0], embedScript)
    XCTAssertTrue(s[1].contains("handlers.SeatMap3DiOS.postMessage(message)"))
    XCTAssertTrue(s[1].contains("window.SeatMap3D.render("))
    XCTAssertTrue(s[1].contains("height: '100%'"))
    XCTAssertTrue(s[1].contains("window.SeatMap3DHost = {"))
    XCTAssertTrue(s[1].contains("post('hostReady', null)"))
    XCTAssertTrue(s[1].contains("code: 'invalid_options'"))
    for callback in ["onReady", "onSelectionChange", "onCheckout", "onHoldExpired", "onError", "onSeatView"] {
      XCTAssertTrue(s[1].contains("\(callback): function"), callback)
    }
  }

  func testRenderGetsOnlyTheValuesThatWereSet() {
    XCTAssertEqual(HostPage.renderConfig(options), ["publicKey": "pk_test_1", "externalEvent": "show-1", "widgetUrl": widget])
    XCTAssertEqual(
      HostPage.renderConfig(SeatMap3DOptions(
        publicKey: "pk_live_1", event: "evt_1", origin: origin, lang: .ar, theme: .dark, accent: "#1E88E5",
        maxSeats: 4, title: "Seats"
      )),
      ["publicKey": "pk_live_1", "event": "evt_1", "lang": "ar", "theme": "dark", "accent": "#1e88e5", "maxSeats": 4, "title": "Seats"]
    )
    XCTAssertEqual(
      HostPage.renderConfig(SeatMap3DOptions(publicKey: "pk", event: "", origin: origin, accent: "blue", maxSeats: 0)),
      ["publicKey": "pk"]
    )
  }

  func testModeVenueAndLayoutGoToRenderOnlyWhenSet() {
    XCTAssertEqual(
      HostPage.renderConfig(SeatMap3DOptions(publicKey: "pk", externalEvent: "x", mode: .book, venue: "", layout: "", origin: origin)),
      ["publicKey": "pk", "externalEvent": "x"]
    )
    XCTAssertEqual(
      HostPage.renderConfig(SeatMap3DOptions(publicKey: "pk", externalEvent: "x", mode: .view, origin: origin)),
      ["publicKey": "pk", "externalEvent": "x", "mode": "view"]
    )
    XCTAssertEqual(
      HostPage.renderConfig(SeatMap3DOptions(
        publicKey: "pk", mode: .view, venue: "ven_shoham_arts", layout: "lay_main", origin: origin, maxSeats: 4
      )),
      ["publicKey": "pk", "mode": "view", "venue": "ven_shoham_arts", "layout": "lay_main", "maxSeats": 4]
    )
    let bridge = scripts(of: HostPage.html(options))[1]
    for key in ["mode", "venue", "layout"] {
      XCTAssertFalse(bridge.contains("\"\(key)\""), key)
    }
    XCTAssertTrue(scripts(of: HostPage.html(SeatMap3DOptions(
      publicKey: "pk", mode: .view, venue: "ven_shoham_arts", origin: origin
    )))[1].contains(#""mode":"view""#))
  }

  func testViewModeAcceptsAVenueAndBookModeRefusesOne() {
    func failure(_ options: SeatMap3DOptions) -> SeatMap3DError? {
      if case let .failure(error) = options.validate() { return error }
      return nil
    }
    XCTAssertEqual(
      try SeatMap3DOptions(publicKey: "pk", mode: .view, venue: "ven_shoham_arts", origin: origin).validate().get(),
      "https://tickets.example.com"
    )
    XCTAssertNoThrow(try SeatMap3DOptions(publicKey: "pk", externalEvent: "x", mode: .view, origin: origin).validate().get())
    XCTAssertEqual(
      failure(SeatMap3DOptions(publicKey: "pk", venue: "ven_shoham_arts", origin: origin)),
      SeatMap3DError(
        code: "invalid_options",
        message: "SeatMap3D: a venue alone can only be shown in view mode (mode: 'view'); to sell seats give event or externalEvent"
      )
    )
    XCTAssertEqual(
      failure(SeatMap3DOptions(publicKey: "pk", mode: .view, venue: "", origin: origin)),
      SeatMap3DError(code: "invalid_options", message: "SeatMap3D: give event, externalEvent or venue")
    )
    // The embed script makes the same checks, with the same messages.
    XCTAssertTrue(embedScript.contains("SeatMap3D: give event, externalEvent or venue"))
    XCTAssertTrue(embedScript.contains("a venue alone can only be shown in view mode (mode: 'view'); to sell seats give event or externalEvent"))
  }

  func testNoLangIsPassedWhenNoneIsGivenSoTheDashboardLanguageApplies() {
    XCTAssertFalse(scripts(of: HostPage.html(options))[1].contains("\"lang\""))
    var fr = options
    fr.lang = .fr
    XCTAssertTrue(scripts(of: HostPage.html(fr))[1].contains(#""lang":"fr""#))
  }

  func testValuesCannotCloseTheScriptElement() {
    let title = "</script><script>alert(1)</script><!--"
    let html = HostPage.html(SeatMap3DOptions(publicKey: "pk", externalEvent: "x", origin: origin, title: title))
    XCTAssertEqual(scripts(of: html).count, 2)
    XCTAssertFalse(html.contains("<script>alert"))
    let lt = "\\" + "u003c"
    XCTAssertTrue(html.contains("\"title\":\"\(lt)/script>\(lt)script>alert(1)\(lt)/script>\(lt)!--\""))
    XCTAssertEqual(HostPage.inlineScript(#"a("</SCRIPT>");b("<!--")"#), #"a("<\/SCRIPT>");b("<\x21--")"#)
    XCTAssertEqual(HostPage.scriptJson(["a": "<b>\u{2028}"]), "{\"a\":\"\(lt)b>\\" + "u2028\"}")
  }

  func testNormalizeOriginAcceptsRegisteredHTTPSOriginsAndLocalTestOriginsOnly() {
    XCTAssertEqual(HostPage.normalizeOrigin("https://Tickets.Example.com/"), "https://tickets.example.com")
    XCTAssertEqual(HostPage.normalizeOrigin("https://tickets.example.com:443"), "https://tickets.example.com")
    XCTAssertEqual(HostPage.normalizeOrigin("https://tickets.example.com:8443"), "https://tickets.example.com:8443")
    XCTAssertEqual(HostPage.normalizeOrigin("http://localhost:5173"), "http://localhost:5173")
    XCTAssertEqual(HostPage.normalizeOrigin("http://127.0.0.1:8080/"), "http://127.0.0.1:8080")
    XCTAssertEqual(HostPage.normalizeOrigin("http://[::1]:3000"), "http://[::1]:3000")
    for bad in [
      "http://tickets.example.com",
      "https://tickets.example.com/shows",
      "tickets.example.com",
      "https://",
      "https://a.com?x=1",
      "https://a.com#x",
      "https://u:p@a.com",
      "https://a b.com",
      "file:///index.html",
      "",
    ] {
      XCTAssertNil(HostPage.normalizeOrigin(bad), bad)
    }
    XCTAssertEqual(HostPage.baseURL(for: "https://tickets.example.com")?.absoluteString, "https://tickets.example.com/")
  }

  func testOnlyTheHostPageAndTheWidgetOriginMayLoadInTheMainFrame() {
    let origin = "https://tickets.example.com"
    XCTAssertTrue(HostPage.isAllowedNavigation("https://tickets.example.com/", origin: origin, widgetUrl: widget))
    XCTAssertTrue(HostPage.isAllowedNavigation("https://tickets.example.com", origin: origin, widgetUrl: widget))
    XCTAssertTrue(HostPage.isAllowedNavigation("about:blank", origin: origin, widgetUrl: widget))
    XCTAssertTrue(HostPage.isAllowedNavigation("https://widget.test/?pk=pk_test_1&embed=1", origin: origin, widgetUrl: widget))
    XCTAssertFalse(HostPage.isAllowedNavigation("https://tickets.example.com/other", origin: origin, widgetUrl: widget))
    XCTAssertFalse(HostPage.isAllowedNavigation("https://tickets.example.com/?x=1", origin: origin, widgetUrl: widget))
    XCTAssertFalse(HostPage.isAllowedNavigation("https://www.openstreetmap.org/copyright", origin: origin, widgetUrl: widget))
    XCTAssertFalse(HostPage.isAllowedNavigation("javascript:alert(1)", origin: origin, widgetUrl: widget))
  }

  func testOptionsAreValidatedAsTheEmbedValidatesThem() {
    XCTAssertEqual(try options.validate().get(), "https://tickets.example.com")

    func failure(_ options: SeatMap3DOptions) -> SeatMap3DError? {
      if case let .failure(error) = options.validate() { return error }
      return nil
    }
    let badOrigin = SeatMap3DOptions(publicKey: "pk", externalEvent: "x", origin: URL(string: "http://tickets.example.com")!)
    XCTAssertEqual(failure(badOrigin)?.code, "invalid_options")
    XCTAssertEqual(
      failure(badOrigin)?.message,
      #"SeatMap3D: origin must be https://host[:port] (registered for your site) or http://localhost:<port>; got "http://tickets.example.com""#
    )
    XCTAssertEqual(
      failure(SeatMap3DOptions(publicKey: "", externalEvent: "x", origin: origin)),
      SeatMap3DError(code: "invalid_options", message: "SeatMap3D: publicKey is required")
    )
    XCTAssertEqual(
      failure(SeatMap3DOptions(publicKey: "pk", event: "", origin: origin)),
      SeatMap3DError(code: "invalid_options", message: "SeatMap3D: give event or externalEvent")
    )
  }

  func testWhatReloadsAndWhatSwitchesInPlace() {
    var next = options
    next.lang = .en
    next.theme = .dark
    XCTAssertFalse(next.needsReload(from: options))
    for change in [
      { (o: inout SeatMap3DOptions) in o.publicKey = "pk_test_2" },
      { $0.event = "evt_2" },
      { $0.externalEvent = "show-2" },
      { $0.mode = .view },
      { $0.venue = "ven_shoham_arts" },
      { $0.layout = "lay_main" },
      { $0.origin = URL(string: "https://other.example.com")! },
      { $0.accent = "#ff0000" },
      { $0.maxSeats = 2 },
      { $0.widgetUrl = nil },
      { $0.title = "Seats" },
    ] {
      var changed = options
      change(&changed)
      XCTAssertTrue(changed.needsReload(from: options))
    }
    var sameAccent = options
    sameAccent.accent = "#FF0000"
    var lowerAccent = options
    lowerAccent.accent = "#ff0000"
    XCTAssertFalse(sameAccent.needsReload(from: lowerAccent))
  }

  func testAccentColorsBecomeRGBHexWithoutAlpha() {
    XCTAssertEqual(AccentColor.hex(red: 1, green: 0.5, blue: 0), "#ff8000")
    XCTAssertEqual(AccentColor.hex(red: 0x1e / 255.0, green: 0x88 / 255.0, blue: 0xe5 / 255.0), "#1e88e5")
    XCTAssertEqual(AccentColor.hex(red: -0.2, green: 1.4, blue: .nan), "#00ff00")
    XCTAssertEqual(AccentColor.hex(CGColor(srgbRed: 0.949, green: 0.714, blue: 0.188, alpha: 0.3)), "#f2b630")
    XCTAssertEqual(AccentColor.hex(CGColor(gray: 1, alpha: 1)), "#ffffff")
    XCTAssertEqual(AccentColor.normalize("#F2B630"), "#f2b630")
    XCTAssertEqual(AccentColor.normalize("#f2b63080"), "#f2b630")
    for bad in ["f2b630", "#f2b63", "#ggg000", "gold", ""] {
      XCTAssertNil(AccentColor.normalize(bad), bad)
    }
  }

  func testSixLanguagesTwoOfThemRightToLeft() {
    XCTAssertEqual(SeatMap3DLang.allCases.map(\.code), ["he", "en", "ar", "ru", "fr", "hi"])
    XCTAssertEqual(SeatMap3DLang.allCases.filter(\.isRTL), [.he, .ar])
    XCTAssertEqual(SeatMap3DLang(code: "hi"), .hi)
    XCTAssertNil(SeatMap3DLang(code: "xx"))
    XCTAssertEqual(SeatMap3DTheme.allCases.map(\.code), ["auto", "light", "dark"])
  }
}
