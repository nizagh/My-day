import SwiftUI
import UIKit

// Design system de MyDay — thème « solde et clients » (maquettes A+C validées le 1er déc. 2026).
// Fond noir profond (ivoire en clair), gros chiffres fins, une couleur par client,
// menthe pour ce qui est positif (temps libre), corail pour ce qui est négatif (découvert, retard).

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
        static let background = Color(light: 0xF6F5F2, dark: 0x0A0B0B)
        static let sheet = Color(light: 0xFAF9F6, dark: 0x121313)
        static let card = Color(light: 0xFFFFFF, dark: 0xFFFFFF, lightAlpha: 1, darkAlpha: 0.05)
        static let text = Color(light: 0x141515, dark: 0xF1F0EC)
        static let textSecondary = Color(light: 0x5C5F66, dark: 0xF1F0EC, darkAlpha: 0.6)
        static let textTertiary = Color(light: 0x8D9096, dark: 0xF1F0EC, darkAlpha: 0.42)
        static let hairline = Color(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.08, darkAlpha: 0.08)
        static let fill = Color(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.05, darkAlpha: 0.07)
        static let track = Color(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.10, darkAlpha: 0.12)
        /// Bouton plein : ivoire sur fond sombre, encre sur fond clair.
        static let inverse = Color(light: 0x141515, dark: 0xF1F0EC)
        static let onInverse = Color(light: 0xFFFFFF, dark: 0x0A0B0B)

        /// Positif : temps libre, solde, fait.
        static let positive = Color(light: 0x1E8A5A, dark: 0x7FD1A8)
        /// Négatif : découvert, retard, dépassement, urgent.
        static let negative = Color(light: 0xD2473A, dark: 0xFF8A7A)
        static let warning = negative
        static let overload = negative
        /// Accent doré de l'app (boutons principaux, +, sélection).
        static let gold = Color(hex: 0xD49A45)
        static let goldLight = Color(hex: 0xF7DDA0)
        static let goldDeep = Color(hex: 0x8A5628)
        static let onGold = Color(hex: 0x1A1209)
        /// Texte mis en avant (jour courant, nouvelle heure) : or lisible sur les deux fonds.
        static let accentText = Color(light: 0x9A6224, dark: 0xE9C27A)

        // Couleurs des clients et des catégories (lisibles en clair et en sombre).
        static let lilac = Color(hex: 0xA99AE0)
        static let mint = Color(hex: 0x7FD1A8)
        static let peach = Color(hex: 0xE7A27C)
        static let sky = Color(hex: 0x8FB8FF)
        static let sand = Color(hex: 0xE9C27A)
        static let rose = Color(hex: 0xE58FB0)
        static let teal = Color(hex: 0x6CCFD0)
        static let slate = Color(hex: 0x9AA5B8)

        /// Palette proposée pour les clients (dans l'ordre de création).
        static let clients: [Color] = [lilac, mint, peach, sky, sand, rose, teal, slate]

        static func client(_ index: Int) -> Color { clients[((index % clients.count) + clients.count) % clients.count] }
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
        static let screen: CGFloat = 22
    }

    enum Radius {
        static let card: CGFloat = 18
        static let control: CGFloat = 16
        static let icon: CGFloat = 12
        static let small: CGFloat = 10
    }

    /// Règles d'animation : ressort doux pour les déplacements, rapide pour les états.
    enum Motion {
        static let spring = Animation.spring(response: 0.42, dampingFraction: 0.86)
        static let quick = Animation.snappy(duration: 0.22)
    }
}

// MARK: - Typographie (police système, suit la taille de texte choisie : Dynamic Type)

extension Font {
    /// Titre d'écran (« Relevé de la semaine »).
    static let dsDisplay = Font.system(.largeTitle, weight: .semibold)
    static let dsTitle = Font.system(.title2, weight: .semibold)
    static let dsTitleSmall = Font.system(.title3, weight: .semibold)
    static let dsHeadline = Font.system(.body, weight: .semibold)
    static let dsBody = Font.system(.body)
    static let dsCallout = Font.system(.subheadline)
    static let dsCaption = Font.system(.footnote)
    static let dsMicro = Font.system(.caption)
    /// Chiffre moyen, fin (tuiles).
    static let dsNumber = Font.system(.title, weight: .light).monospacedDigit()
}
