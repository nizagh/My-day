import SwiftUI

// Composants réutilisables du design system.

/// Fond des écrans : noir profond (ou ivoire en clair) avec des lueurs très douces.
struct ScreenBackground: View {
    var glow: Color = DS.Palette.sage
    var secondGlow: Color = DS.Palette.copper
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let strength = scheme == .dark ? 0.22 : 0.12
        ZStack {
            DS.Palette.background
            RadialGradient(colors: [glow.opacity(strength), .clear], center: UnitPoint(x: 0.1, y: 0.15),
                           startRadius: 0, endRadius: 320)
            RadialGradient(colors: [secondGlow.opacity(strength * 0.75), .clear], center: UnitPoint(x: 0.95, y: 0.55),
                           startRadius: 0, endRadius: 300)
        }
        .ignoresSafeArea()
    }
}

/// Grand titre serif italique + sous-titre.
struct ScreenTitle: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.xs) {
            Text(title)
                .font(.dsDisplay)
                .foregroundStyle(DS.Palette.text)
                .accessibilityAddTraits(.isHeader)
            if let subtitle {
                Text(subtitle)
                    .font(.dsCallout)
                    .foregroundStyle(DS.Palette.textSecondary)
            }
        }
    }
}

/// Pastille en verre teinté dont la hauteur suit la durée (frise de la journée).
struct CapsuleIcon: View {
    let symbol: String
    let tint: Color
    var width: CGFloat = 50
    var height: CGFloat = 50
    var highlighted = false
    var dimmed = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: width / 2, style: .continuous)
        ZStack {
            shape.fill(tint)
            shape.fill(LinearGradient(colors: [.white.opacity(0.22), .black.opacity(0.38)],
                                      startPoint: .top, endPoint: .bottom))
            shape.strokeBorder(.white.opacity(0.14), lineWidth: 1)
            Image(systemName: symbol)
                .font(.system(size: width * 0.38, weight: .medium))
                .foregroundStyle(.white)
        }
        .frame(width: width, height: height)
        .opacity(dimmed ? 0.55 : 1)
        .shadow(color: highlighted ? tint.opacity(0.45) : .clear, radius: 14, y: 6)
        .overlay {
            if highlighted {
                shape.inset(by: -4).strokeBorder(tint.opacity(0.35), lineWidth: 3)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Case à cocher arrondie, avec retour haptique.
struct CheckBox: View {
    let isOn: Bool
    var tint: Color = DS.Palette.gold
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                RoundedRectangle(cornerRadius: DS.Radius.check, style: .continuous)
                    .fill(isOn ? AnyShapeStyle(tint) : AnyShapeStyle(DS.Palette.fill))
                RoundedRectangle(cornerRadius: DS.Radius.check, style: .continuous)
                    .strokeBorder(isOn ? .clear : DS.Palette.track, lineWidth: 1)
                if isOn {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .frame(width: 26, height: 26)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(DS.Motion.quick, value: isOn)
        .sensoryFeedback(.success, trigger: isOn) { _, new in new }
        .accessibilityLabel(label)
        .accessibilityValue(isOn ? "Faite" : "À faire")
        .accessibilityAddTraits(isOn ? [.isSelected] : [])
    }
}

/// Bouton principal doré.
struct GoldButtonStyle: ButtonStyle {
    var height: CGFloat = 52

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.dsHeadline)
            .foregroundStyle(DS.Palette.onGold)
            .frame(maxWidth: .infinity, minHeight: height)
            .padding(.horizontal, DS.Space.l)
            .background {
                Capsule().fill(RadialGradient(colors: [DS.Palette.goldLight, DS.Palette.gold, DS.Palette.goldDeep],
                                              center: UnitPoint(x: 0.3, y: 0.2), startRadius: 0, endRadius: 220))
                    .overlay(Capsule().strokeBorder(.white.opacity(0.3), lineWidth: 0.5))
                    .shadow(color: DS.Palette.gold.opacity(0.3), radius: 12, y: 6)
            }
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(DS.Motion.quick, value: configuration.isPressed)
    }
}

/// Bouton secondaire : capsule discrète, ou pleine (claire sur sombre) si `prominent`.
struct PillButtonStyle: ButtonStyle {
    var prominent = false
    var height: CGFloat = 36
    var fullWidth = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(.subheadline, weight: prominent ? .semibold : .medium))
            .foregroundStyle(prominent ? DS.Palette.onInverse : DS.Palette.text)
            .padding(.horizontal, 14)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: height)
            .background(Capsule().fill(prominent ? DS.Palette.inverse : DS.Palette.fill))
            .overlay(Capsule().strokeBorder(prominent ? .clear : DS.Palette.hairline, lineWidth: 1))
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.75 : 1)
            .animation(DS.Motion.quick, value: configuration.isPressed)
    }
}

/// Bouton rond flottant « + » (doré).
struct FloatingAddButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 62, height: 62)
                .background {
                    Circle().fill(RadialGradient(colors: [DS.Palette.goldLight, DS.Palette.gold, DS.Palette.goldDeep],
                                                 center: UnitPoint(x: 0.32, y: 0.26), startRadius: 0, endRadius: 46))
                        .overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: 0.5))
                        .shadow(color: DS.Palette.gold.opacity(0.45), radius: 16, y: 8)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Ajouter une tâche")
    }
}

/// Carte sobre (fond très léger, bord fin).
struct CardModifier: ViewModifier {
    var padding: CGFloat = DS.Space.l

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous).fill(DS.Palette.card))
            .overlay(RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous)
                .strokeBorder(DS.Palette.hairline, lineWidth: 1))
    }
}

extension View {
    func dsCard(padding: CGFloat = DS.Space.l) -> some View { modifier(CardModifier(padding: padding)) }
}

/// Petit intitulé de section.
struct SectionLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(.footnote, weight: .semibold))
            .foregroundStyle(DS.Palette.textSecondary)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Puce « intitulé + valeur » (saisie rapide).
struct ValueChip: View {
    let label: String
    let value: String

    var body: some View {
        HStack(spacing: 6) {
            Text(label).foregroundStyle(DS.Palette.textSecondary)
            Text(value).foregroundStyle(DS.Palette.text)
        }
        .font(.dsCallout)
        .padding(.horizontal, 12)
        .frame(minHeight: 36)
        .background(Capsule().fill(DS.Palette.fill))
        .overlay(Capsule().strokeBorder(DS.Palette.hairline, lineWidth: 1))
    }
}
