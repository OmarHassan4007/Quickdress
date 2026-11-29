import Foundation

public enum FormalityKeywords {
    public static let english: [String] = [
        "interview",
        "presentation",
        "defense",
        "defence",
        "viva",
        "conference",
        "ceremony",
        "graduation",
        "wedding",
        "formal",
    ]

    public static let arabic: [String] = [
        "مقابلة",
        "عرض",
        "مؤتمر",
        "حفل",
        "تخرج",
        "فرح",
    ]

    public static var all: [String] {
        english + arabic
    }

    public static func isFormal(_ title: String) -> Bool {
        let folded = withoutArabicMarks(title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil))
        let words = folded.split { !$0.isLetter }.map(String.init)
        let englishMatch = english.contains { keyword in
            words.contains { $0.hasPrefix(keyword) }
        }
        let arabicMatch = arabic.contains { folded.contains($0) }
        return englishMatch || arabicMatch
    }

    private static func withoutArabicMarks(_ text: String) -> String {
        var scalars = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            let value = scalar.value
            let isMark = (0x064B...0x065F).contains(value)
                || value == 0x0640
                || value == 0x0670
                || (0x06D6...0x06ED).contains(value)
            if !isMark {
                scalars.append(scalar)
            }
        }
        return String(scalars)
    }
}
