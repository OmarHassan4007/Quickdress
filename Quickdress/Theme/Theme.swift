import SwiftUI
import UIKit
import CoreText
import QuickdressCore

/// The claim-ticket look: colours, type and the category tag colours.
/// See Design/Add item interface, section 1.
enum Theme {
    // Each colour has a light and a dark value. In dark mode the counter is dark wood-brown,
    // receipt paper is a dim warm grey, and ink turns light. Paper tags and the day ticket keep
    // their colours: they are physical paper, so text printed on them uses `printInk`.
    static let ground = Color(light: 0xF3F1EC, dark: 0x1C1A17)
    static let ink = Color(light: 0x141414, dark: 0xEEEAE3)
    static let secondaryInk = Color(light: 0x57534C, dark: 0xABA59A)
    static let paper = Color(light: 0xFCFBF8, dark: 0x2B2824)
    static let stamp = Color(light: 0xC2185B, dark: 0xEC6A97)
    static let buttonOff = Color(light: 0xD9D5CD, dark: 0x3A3732)
    static let buttonOffInk = Color(light: 0x5F5B54, dark: 0xA39D92)
    static let blankTag = Color(hex: 0xFCFBF8)
    static let rule = Color(light: 0xD8D4CC, dark: 0x3D3934)
    static let string = Color(hex: 0xB59E70)
    /// Text on the stub and on anything filled with ink: white in light mode, the counter in dark.
    static let onInk = Color(light: 0xFFFFFF, dark: 0x1C1A17)
    /// Ink printed on paper tags and the day ticket, which stay light in both modes.
    static let printInk = Color(hex: 0x141414)
    /// Stamp ink on paper tags and the day ticket.
    static let printStamp = Color(hex: 0xC2185B)
    /// The canary card stock of the day ticket on Today.
    static let dayTicket = Color(hex: 0xF6E27A)

    /// Registers the bundled fonts once at launch.
    static func registerFonts() {
        for name in ["PragatiNarrow-Bold", "ChivoMono-Regular", "ChivoMono-Medium"] {
            guard let url = Bundle.main.url(forResource: name, withExtension: "ttf") else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }

}

extension Font {
    /// Statements: titles, the stub label, sheet headings, text buttons.
    static func statement(_ size: CGFloat, relativeTo style: Font.TextStyle = .title) -> Font {
        .custom("PragatiNarrow-Bold", size: size, relativeTo: style)
    }

    /// Ticket text: everything printed on a receipt, tag or ticket.
    static func ticket(_ size: CGFloat, relativeTo style: Font.TextStyle = .body, medium: Bool = false) -> Font {
        .custom(medium ? "ChivoMono-Medium" : "ChivoMono-Regular", size: size, relativeTo: style)
    }
}

extension Color {
    /// A colour that follows the light or dark appearance.
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            UIColor(Color(hex: traits.userInterfaceStyle == .dark ? dark : light))
        })
    }

    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255
        )
    }
}

extension QuickdressCore.Category {
    /// The tag colour for this category, the same on every screen.
    var tagColour: Color {
        switch self {
        case .top: return Color(hex: 0xBDE8D2)
        case .bottom: return Color(hex: 0xF7B9C8)
        case .outerwear: return Color(hex: 0xBFD9F2)
        case .shoes: return Color(hex: 0xD9C6F0)
        case .accessory: return Color(hex: 0xF9C9A6)
        }
    }
}

extension ClothingItem {
    /// "No. 032".
    var tagText: String { Self.tagText(number) }

    static func tagText(_ number: Int) -> String {
        String(format: "No. %03d", number)
    }
}

extension Image {
    /// An image shipped as a loose file in the app bundle (the stamp images).
    static func bundled(_ name: String) -> Image {
        if let image = UIImage(named: name) {
            return Image(uiImage: image)
        }
        return Image(systemName: "seal")
    }
}

extension Color {
    init(rgb: RGB) {
        self.init(.sRGB, red: rgb.red, green: rgb.green, blue: rgb.blue)
    }
}

extension RGB {
    /// The colour the user picked with the colour wheel or eyedropper.
    init(colour: Color) {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        UIColor(colour).getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        self.init(Double(red), Double(green), Double(blue))
    }
}

extension ClothingItem {
    /// The exact colour when there is one, otherwise the palette colour.
    var swatch: Color {
        exactColour.flatMap(RGB.init(hex:)).map(Color.init(rgb:)) ?? colour.swatch
    }
}
