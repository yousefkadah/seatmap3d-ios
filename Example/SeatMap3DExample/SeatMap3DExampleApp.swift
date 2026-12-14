// A ticket screen with the SeatMap3D picker.
//
// Run as is to try the built-in demo against a local widget (npm run dev -w @seatmap3d/widget), or
// pass your own values as environment variables (in the scheme, or SIMCTL_CHILD_<NAME> with
// `xcrun simctl launch`): SEATMAP3D_PUBLIC_KEY, SEATMAP3D_ORIGIN, SEATMAP3D_EVENT,
// SEATMAP3D_VENUE (the view-only screen), SEATMAP3D_WIDGET_URL (empty uses the hosted widget) and
// CHECKOUT_URL.
import SeatMap3D
import SwiftUI

enum Config {
  private static let env = ProcessInfo.processInfo.environment

  /// The built-in demo key runs without a backend. Use your own pk_live_ / pk_test_ key.
  static let publicKey = env["SEATMAP3D_PUBLIC_KEY"] ?? "pk_test_demo"
  /// A registered origin of your site, such as https://tickets.example.com. The app never loads
  /// anything from it; the widget only runs as a page of that origin.
  static let origin = URL(string: env["SEATMAP3D_ORIGIN"] ?? "http://localhost:8080")!
  static let externalEvent = env["SEATMAP3D_EVENT"] ?? "teddy-football-demo-2027"
  /// A venue from the SeatMap3D library, for the view-only screen.
  static let venue = env["SEATMAP3D_VENUE"] ?? "ven_shoham_arts"
  /// The local widget. Empty uses the hosted widget.
  static let widgetUrl: URL? = {
    let value = env["SEATMAP3D_WIDGET_URL"] ?? "http://localhost:5173/"
    return value.isEmpty ? nil : URL(string: value)
  }()
  /// Your backend's checkout endpoint. It verifies the hold with your secret key, which never
  /// ships in the app. Unset: the example only shows the hold id.
  static let checkoutUrl = env["CHECKOUT_URL"].flatMap(URL.init(string:))
}

@main
struct SeatMap3DExampleApp: App {
  var body: some Scene {
    WindowGroup {
      NavigationView { TicketsScreen() }
        .navigationViewStyle(.stack)
    }
  }
}

struct TicketsScreen: View {
  @State private var seats = SeatMap3DController()
  @State private var selection: SeatMap3DSelection?
  @State private var eventName = ""
  @State private var theme: SeatMap3DTheme = .dark
  @State private var accent: Color?
  @State private var notice: String?

  var body: some View {
    VStack(spacing: 0) {
      SeatMap3DView(
        publicKey: Config.publicKey,
        externalEvent: Config.externalEvent,
        origin: Config.origin,
        theme: theme,
        accent: accent,
        maxSeats: 6,
        widgetUrl: Config.widgetUrl,
        controller: seats,
        onReady: { ready in eventName = ready.eventName },
        onSelectionChange: { selection = $0 },
        onCheckout: { selection in Task { await checkout(selection) } },
        onHoldExpired: { notice = "Your seats were released. Please pick them again." },
        onError: { error in notice = "\(error.code): \(error.message)" }
        // onExternalLink: leave it out and links open in the system browser.
      )

      HStack {
        VStack(alignment: .leading) {
          Text(summary).font(.headline)
          if let expiresAt = selection?.expiresAt {
            Text("Held until \(expiresAt.formatted(date: .omitted, time: .shortened))").font(.caption)
          }
        }
        Spacer()
        Button("Clear") { seats.clearSelection() }
      }
      .padding()
    }
    .navigationTitle(eventName)
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItemGroup(placement: .navigationBarTrailing) {
        NavigationLink {
          HallScreen()
        } label: {
          Image(systemName: "eye")
        }
        .accessibilityLabel("The hall, view only")

        Button {
          theme = theme == .dark ? .light : .dark
        } label: {
          Image(systemName: "circle.lefthalf.filled")
        }
        .accessibilityLabel("Theme")

        Menu {
          Button("Default") { accent = nil }
          Button("Blue") { accent = Color(red: 0.12, green: 0.53, blue: 0.9) }
          Button("Green") { accent = Color(red: 0.2, green: 0.7, blue: 0.4) }
        } label: {
          Image(systemName: "paintpalette")
        }
        .accessibilityLabel("Accent")

        Menu {
          ForEach(SeatMap3DLang.allCases, id: \.self) { lang in
            Button(lang.code) { seats.setLang(lang) }
          }
        } label: {
          Image(systemName: "globe")
        }
        .accessibilityLabel("Language")
      }
    }
    .alert(notice ?? "", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
      Button("OK", role: .cancel) {}
    }
  }

  private var summary: String {
    guard let selection, !selection.isEmpty else { return "Pick your seats" }
    return "\(selection.seats.count) seats · \(formatPrice(selection.total, selection.currency))"
  }

  private func checkout(_ selection: SeatMap3DSelection) async {
    guard let holdId = selection.holdId else { return }
    guard let url = Config.checkoutUrl else {
      notice = "Send hold \(holdId) to your server to verify and book it."
      return
    }
    // Send only the hold id. The server reads the seats and the price with GET /v1/holds/{hold_id}.
    var request = URLRequest(url: url)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    request.httpBody = try? JSONEncoder().encode(["holdId": holdId])
    do {
      let (_, response) = try await URLSession.shared.data(for: request)
      let ok = (response as? HTTPURLResponse)?.statusCode == 200
      notice = ok ? "Order created. Continue to payment." : "Your seats were released."
    } catch {
      notice = "Could not reach the server."
    }
  }
}

/// View only: a hall from the SeatMap3D library in 3D, with the view from any seat and no prices or
/// booking. Use `externalEvent` instead of `venue` for an event's hall.
struct HallScreen: View {
  @State private var notice: String?
  /// The seat whose view is showing.
  @State private var viewed: SeatMap3DViewedSeat?

  var body: some View {
    SeatMap3DView(
      publicKey: Config.publicKey,
      mode: .view,
      venue: Config.venue,
      origin: Config.origin,
      theme: .dark,
      widgetUrl: Config.widgetUrl,
      onError: { error in notice = "\(error.code): \(error.message)" },
      onSeatView: { seat in viewed = seat }
    )
    .safeAreaInset(edge: .bottom) {
      Text(viewed.map { "\($0.sectionLabel), row \($0.rowLabel), seat \($0.seatLabel)" } ?? "Pick a seat to see its view")
        .font(.headline)
        .frame(maxWidth: .infinity)
        .padding()
        .background(.bar)
    }
    .navigationTitle("The hall")
    .navigationBarTitleDisplayMode(.inline)
    .alert(notice ?? "", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
      Button("OK", role: .cancel) {}
    }
  }
}

/// Prices are integers in the currency's minor unit (agorot, fils, cents...).
func formatPrice(_ minor: Int, _ currency: String) -> String {
  let format = NumberFormatter()
  format.numberStyle = .currency
  format.currencyCode = currency
  let digits = format.maximumFractionDigits
  return format.string(from: NSNumber(value: Double(minor) / pow(10, Double(digits)))) ?? "\(minor) \(currency)"
}
