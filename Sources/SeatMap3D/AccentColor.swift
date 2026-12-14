import CoreGraphics
import Foundation
#if canImport(UIKit)
import UIKit
#endif
#if canImport(SwiftUI)
import SwiftUI
#endif

/// The accent color as the widget takes it: `#rrggbb` in sRGB, without alpha.
enum AccentColor {
  /// `#rrggbb` for a color, converted to sRGB. Alpha is dropped; components outside sRGB are
  /// clamped. Nil if the color cannot be converted.
  static func hex(_ color: CGColor) -> String? {
    guard let srgb = CGColorSpace(name: CGColorSpace.sRGB),
          let converted = color.converted(to: srgb, intent: .defaultIntent, options: nil),
          let c = converted.components, c.count >= 3
    else { return nil }
    return hex(red: c[0], green: c[1], blue: c[2])
  }

  static func hex(red: CGFloat, green: CGFloat, blue: CGFloat) -> String {
    func byte(_ value: CGFloat) -> Int {
      guard value.isFinite else { return 0 }
      return Int((min(max(value, 0), 1) * 255).rounded())
    }
    return String(format: "#%02x%02x%02x", byte(red), byte(green), byte(blue))
  }

  /// `#rrggbb` (lowercase) for a hex string `#rrggbb` or `#rrggbbaa`, or nil for anything else.
  static func normalize(_ value: String) -> String? {
    let hex = value.trimmingCharacters(in: .whitespaces)
    guard hex.hasPrefix("#") else { return nil }
    let digits = hex.dropFirst()
    guard digits.count == 6 || digits.count == 8, digits.allSatisfy(\.isHexDigit) else { return nil }
    return "#" + digits.prefix(6).lowercased()
  }

  #if canImport(UIKit)
  static func hex(_ color: UIColor) -> String? { hex(color.cgColor) }
  #endif

  #if canImport(SwiftUI) && canImport(UIKit)
  static func hex(_ color: Color) -> String? { hex(UIColor(color)) }
  #endif
}
