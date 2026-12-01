import SwiftUI

/// Écran affiché quand l'app est verrouillée (ou masquée dans le sélecteur d'apps).
struct LockScreenView: View {
    /// `false` : simple masque dans le sélecteur d'apps, sans bouton.
    var showsButton = true
    @Environment(AppLock.self) private var lock

    var body: some View {
        ZStack {
            ScreenBackground(glow: DS.Palette.lilac)
            VStack(spacing: DS.Space.l) {
                Image(systemName: "hourglass")
                    .font(.system(size: 44, weight: .light))
                    .foregroundStyle(DS.Palette.text)
                Text("MyDay").font(.system(.largeTitle, weight: .semibold))
                Text("Verrouillée").font(.dsCallout).foregroundStyle(DS.Palette.textSecondary)
                if showsButton {
                    Button {
                        Task { await lock.unlock() }
                    } label: {
                        Label("Déverrouiller", systemImage: lock.biometryName == "Touch ID" ? "touchid" : "faceid")
                            .padding(.horizontal, DS.Space.l)
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .frame(maxWidth: 240)
                    .padding(.top, DS.Space.xl)
                    .disabled(lock.isAuthenticating)
                    if let error = lock.lastError {
                        Text(error)
                            .font(.dsCaption)
                            .foregroundStyle(DS.Palette.negative)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, DS.Space.xxl)
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
    }
}
