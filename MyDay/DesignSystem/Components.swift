import SwiftUI

// Composants réutilisables du design system (thème « solde et clients »).

/// Fond des écrans : noir profond (ou ivoire en clair), avec une lueur facultative très douce.
struct ScreenBackground: View {
    var glow: Color?
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            DS.Palette.background
            if let glow {
                RadialGradient(colors: [glow.opacity(scheme == .dark ? 0.18 : 0.10), .clear],
                               center: UnitPoint(x: 0.5, y: 0.2), startRadius: 0, endRadius: 360)
            }
        }
        .ignoresSafeArea()
    }
}

/// Petite ligne de contexte (date) + titre d'écran.
struct ScreenTitle: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: DS.Space.xs) {
            if let subtitle {
                Text(subtitle)
                    .font(.dsCallout)
                    .foregroundStyle(DS.Palette.textSecondary)
            }
            Text(title)
                .font(.dsDisplay)
                .foregroundStyle(DS.Palette.text)
                .accessibilityAddTraits(.isHeader)
        }
    }
}

/// Grand chiffre fin (« 2 h 40 »), qui suit la taille de texte choisie.
struct HeroNumber: View {
    let text: String
    var color: Color = DS.Palette.text
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 72

    var body: some View {
        Text(text)
            .font(.system(size: size, weight: .light))
            .monospacedDigit()
            .tracking(-2.5)
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .contentTransition(.numericText())
    }
}

/// Icône dans un carré arrondi teinté (relevé, listes).
struct CapsuleIcon: View {
    let symbol: String
    let tint: Color
    var width: CGFloat = 38
    var height: CGFloat = 38
    var highlighted = false
    var dimmed = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: min(width, height) * 0.32, style: .continuous)
        ZStack {
            shape.fill(tint.opacity(highlighted ? 0.32 : 0.16))
            if highlighted { shape.strokeBorder(tint.opacity(0.6), lineWidth: 1) }
            Image(systemName: symbol)
                .font(.system(size: min(width, height) * 0.42, weight: .medium))
                .foregroundStyle(tint)
        }
        .frame(width: width, height: height)
        .opacity(dimmed ? 0.45 : 1)
        .accessibilityHidden(true)
    }
}

/// Pastille ronde d'un client, avec ses initiales.
struct ClientAvatar: View {
    let initials: String
    let color: Color
    var size: CGFloat = 40
    var glow = false

    var body: some View {
        Text(initials)
            .font(.system(size: size * 0.36, weight: .bold))
            .foregroundStyle(Color(hex: 0x0A0B0B))
            .frame(width: size, height: size)
            .background(Circle().fill(color))
            .background(Circle().fill(color.opacity(glow ? 0.25 : 0)).padding(-size * 0.15))
            .accessibilityHidden(true)
    }
}

/// Case ronde à cocher, avec retour haptique.
struct CheckBox: View {
    let isOn: Bool
    var tint: Color = DS.Palette.gold
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().strokeBorder(isOn ? .clear : DS.Palette.track, lineWidth: 1.5)
                if isOn {
                    Circle().fill(tint)
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color(hex: 0x0A0B0B))
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .frame(width: 24, height: 24)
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

/// Bouton principal doré. `tint` pour une autre couleur pleine.
struct PrimaryButtonStyle: ButtonStyle {
    var height: CGFloat = 52
    var tint: Color?

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.dsHeadline)
            .foregroundStyle(tint == nil ? DS.Palette.onGold : Color(hex: 0x0A0B0B))
            .frame(maxWidth: .infinity, minHeight: height)
            .padding(.horizontal, DS.Space.l)
            .background {
                if let tint {
                    Capsule().fill(tint)
                } else {
                    Capsule().fill(RadialGradient(colors: [DS.Palette.goldLight, DS.Palette.gold, DS.Palette.goldDeep],
                                                  center: UnitPoint(x: 0.3, y: 0.2), startRadius: 0, endRadius: 220))
                        .overlay(Capsule().strokeBorder(.white.opacity(0.3), lineWidth: 0.5))
                        .shadow(color: DS.Palette.gold.opacity(0.3), radius: 12, y: 6)
                }
            }
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(DS.Motion.quick, value: configuration.isPressed)
    }
}

/// Bouton secondaire : capsule discrète, ou pleine si `prominent`.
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
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.75 : 1)
            .animation(DS.Motion.quick, value: configuration.isPressed)
    }
}

/// Bouton rond flottant « + » doré.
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
    var tint: Color?

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous)
                .fill(tint.map { $0.opacity(0.08) } ?? DS.Palette.card))
            .overlay(RoundedRectangle(cornerRadius: DS.Radius.card, style: .continuous)
                .strokeBorder(tint.map { $0.opacity(0.25) } ?? DS.Palette.hairline, lineWidth: 1))
    }
}

extension View {
    func dsCard(padding: CGFloat = DS.Space.l, tint: Color? = nil) -> some View {
        modifier(CardModifier(padding: padding, tint: tint))
    }
}

/// Intitulé de section.
struct SectionLabel: View {
    let text: String
    var trailing: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(text)
                .font(.dsTitleSmall)
                .foregroundStyle(DS.Palette.text)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if let trailing {
                Text(trailing).font(.dsCaption).foregroundStyle(DS.Palette.textSecondary)
            }
        }
    }
}

/// Petite étiquette de couleur (« 1 relance », « urgent »).
struct Tag: View {
    let text: String
    var color: Color = DS.Palette.negative

    var body: some View {
        Text(text)
            .font(.system(.caption, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 10)
            .frame(minHeight: 26)
            .background(Capsule().fill(color.opacity(0.14)))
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
    }
}

/// Barre découpée en segments colorés (solde du jour).
struct SegmentBar: View {
    struct Segment: Identifiable {
        let id: String
        let value: Int
        let color: Color
        var hatched = false
    }

    let segments: [Segment]
    var height: CGFloat = 14

    var body: some View {
        GeometryReader { geo in
            let total = max(1, segments.reduce(0) { $0 + max(0, $1.value) })
            let visible = segments.filter { $0.value > 0 }
            let gaps = CGFloat(max(0, visible.count - 1)) * 3
            HStack(spacing: 3) {
                ForEach(visible) { segment in
                    let width = max(4, (geo.size.width - gaps) * CGFloat(segment.value) / CGFloat(total))
                    Group {
                        if segment.hatched {
                            Rectangle().fill(DS.Palette.fill)
                                .overlay(Hatch().stroke(segment.color, lineWidth: 1.5).clipped())
                        } else {
                            Rectangle().fill(segment.color)
                        }
                    }
                    .frame(width: width)
                }
            }
            .clipShape(Capsule())
        }
        .frame(height: height)
        .animation(DS.Motion.spring, value: segments.map(\.value))
        .accessibilityHidden(true)
    }
}

/// Hachures (temps libre).
private struct Hatch: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        var x = -rect.height
        while x < rect.width {
            p.move(to: CGPoint(x: x, y: rect.height))
            p.addLine(to: CGPoint(x: x + rect.height, y: 0))
            x += 8
        }
        return p
    }
}
