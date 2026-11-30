import SwiftUI
import UIKit

// Design system de MyDay (maquettes validées « Version 2 (sombre) »).
// Sombre par défaut, avec un mode clair équivalent. Une seule couleur d'accent : l'or.

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: alpha)
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(uiColor: UIColor(hex: hex, alpha: CGFloat(alpha)))
    }

    /// Couleur qui change entre le mode clair et le mode sombre.
    init(light: UInt32, dark: UInt32, lightAlpha: Double = 1, darkAlpha: Double = 1) {
        self.init(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark
                ? UIColor(hex: dark, alpha: CGFloat(darkAlpha))
                : UIColor(hex: light, alpha: CGFloat(lightAlpha))
        })
    }
}

enum DS {
    enum Palette {
        static let background = Color(light: 0xF3F2EE, dark: 0x0C0D0D)
        static let sheet = Color(light: 0xF7F6F2, dark: 0x141515)
        static let card = Color(light: 0xFFFFFF, dark: 0xFFFFFF, lightAlpha: 1, darkAlpha: 0.045)
        static let text = Color(light: 0x17181A, dark: 0xF2F1EE)
        static let textSecondary = Color(light: 0x5A5D63, dark: 0xF2F1EE, darkAlpha: 0.64)
        static let textTertiary = Color(light: 0x8A8D93, dark: 0xF2F1EE, darkAlpha: 0.45)
        static let hairline = Color(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.08, darkAlpha: 0.09)
        static let fill = Color(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.05, darkAlpha: 0.08)
        static let track = Color(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.10, darkAlpha: 0.12)
        /// Bouton clair sur fond sombre (et l'inverse en mode clair).
        static let inverse = Color(light: 0x17181A, dark: 0xF2F1EE, darkAlpha: 0.94)
        static let onInverse = Color(light: 0xFFFFFF, dark: 0x121313)

        static let gold = Color(hex: 0xD49A45)
        static let goldLight = Color(hex: 0xF7DDA0)
        static let goldDeep = Color(hex: 0x8A5628)
        static let onGold = Color(hex: 0x1A1209)
        /// Texte d'accent (or lisible sur les deux fonds).
        static let accentText = Color(light: 0x9A6224, dark: 0xE9C27A)
        /// Retard, attention.
        static let warning = Color(light: 0xB4410B, dark: 0xE7B49A)
        /// Surcharge.
        static let overload = Color(light: 0xC2410C, dark: 0xF0A08A)

        // Teintes des pastilles (catégories)
        static let sage = Color(hex: 0x8FAA74)
        static let copper = Color(hex: 0xC98C6C)
        static let lilac = Color(hex: 0x9C8CC0)
        static let amber = Color(hex: 0xD9AE62)
        static let slate = Color(hex: 0x7E97B8)
        static let rose = Color(hex: 0xC7848F)
    }

    /// Espacements (multiples de 4).
    enum Space {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 20
        static let xxl: CGFloat = 28
        /// Marge latérale des écrans.
        static let screen: CGFloat = 20
    }

    enum Radius {
        static let card: CGFloat = 22
        static let control: CGFloat = 18
        static let small: CGFloat = 10
        static let check: CGFloat = 8
    }

    /// Règles d'animation : ressort doux pour les déplacements, rapide pour les états.
    enum Motion {
        static let spring = Animation.spring(response: 0.42, dampingFraction: 0.86)
        static let quick = Animation.snappy(duration: 0.22)
    }
}

// MARK: - Typographie (suit la taille de texte choisie dans Réglages, Dynamic Type)

extension Font {
    /// Grand titre serif italique (« Ta journée »).
    static let dsDisplay = Font.system(.largeTitle, design: .serif, weight: .regular).italic()
    /// Titre serif italique plus petit (feuilles, cartes).
    static let dsTitle = Font.system(.title, design: .serif, weight: .regular).italic()
    static let dsTitleSmall = Font.system(.title3, design: .serif, weight: .regular).italic()
    static let dsHeadline = Font.system(.body, weight: .semibold)
    static let dsBody = Font.system(.body)
    static let dsCallout = Font.system(.subheadline)
    static let dsCaption = Font.system(.footnote)
    static let dsMicro = Font.system(.caption)
    static let dsNumber = Font.system(.title, design: .default, weight: .semibold)
}
