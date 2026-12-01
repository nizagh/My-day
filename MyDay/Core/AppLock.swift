import Foundation
import LocalAuthentication
import Observation

/// Verrouillage de l'app par Face ID (ou Touch ID / code de l'iPhone).
@MainActor
@Observable
final class AppLock {
    /// Façon de déverrouiller.
    enum Method: String, CaseIterable, Identifiable {
        /// Face ID, et le code de l'iPhone si Face ID échoue (recommandé).
        case biometricsOrPasscode
        /// Face ID uniquement (pas de code de secours).
        case biometricsOnly

        var id: String { rawValue }
    }

    var isEnabled: Bool {
        didSet { defaults.set(isEnabled, forKey: Keys.enabled) }
    }
    /// Délai avant de reverrouiller quand on quitte l'app (secondes ; 0 = immédiatement).
    var delay: Int {
        didSet { defaults.set(delay, forKey: Keys.delay) }
    }
    var method: Method {
        didSet { defaults.set(method.rawValue, forKey: Keys.method) }
    }
    /// Masque le contenu dans le sélecteur d'apps.
    var hidePreview: Bool {
        didSet { defaults.set(hidePreview, forKey: Keys.hidePreview) }
    }

    private(set) var isLocked: Bool
    private(set) var isAuthenticating = false
    private(set) var lastError: String?

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var leftAt: Date?

    private enum Keys {
        static let enabled = "myday.lock.enabled"
        static let delay = "myday.lock.delay"
        static let method = "myday.lock.method"
        static let hidePreview = "myday.lock.hidePreview"
    }

    struct Delay: Identifiable, Sendable {
        let seconds: Int
        let label: String
        var id: Int { seconds }
    }

    static let delays: [Delay] = [
        Delay(seconds: 0, label: "Immédiatement"), Delay(seconds: 60, label: "Après 1 minute"),
        Delay(seconds: 300, label: "Après 5 minutes"), Delay(seconds: 900, label: "Après 15 minutes"),
        Delay(seconds: 3600, label: "Après 1 heure"),
    ]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let enabled = defaults.bool(forKey: Keys.enabled)
        isEnabled = enabled
        delay = defaults.object(forKey: Keys.delay) as? Int ?? 60
        method = Method(rawValue: defaults.string(forKey: Keys.method) ?? "") ?? .biometricsOrPasscode
        hidePreview = defaults.object(forKey: Keys.hidePreview) as? Bool ?? true
        isLocked = enabled
    }

    /// Nom de la biométrie de l'appareil (« Face ID », « Touch ID »), ou `nil` s'il n'y en a pas.
    var biometryName: String? {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &error) else { return nil }
        switch context.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        case .opticID: return "Optic ID"
        default: return nil
        }
    }

    /// Un code est-il réglé sur l'iPhone (indispensable pour verrouiller) ?
    var canLock: Bool {
        LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
    }

    func methodLabel(_ method: Method) -> String {
        let bio = biometryName ?? "Face ID"
        switch method {
        case .biometricsOrPasscode: return "\(bio), sinon le code"
        case .biometricsOnly: return "\(bio) uniquement"
        }
    }

    // MARK: - Cycle de vie

    func didEnterBackground() {
        leftAt = Date()
        if isEnabled && delay == 0 { isLocked = true }
    }

    func didBecomeActive() {
        guard isEnabled else { isLocked = false; return }
        if let leftAt, Date().timeIntervalSince(leftAt) >= Double(delay) { isLocked = true }
        leftAt = nil
    }

    // MARK: - Authentification

    /// Demande Face ID / le code. Renvoie `true` si c'est bon.
    @discardableResult
    func authenticate(reason: String = "Déverrouiller MyDay") async -> Bool {
        guard !isAuthenticating else { return false }
        isAuthenticating = true
        defer { isAuthenticating = false }
        let context = LAContext()
        context.localizedCancelTitle = "Annuler"
        let policy: LAPolicy
        switch method {
        case .biometricsOnly where biometryName != nil:
            policy = .deviceOwnerAuthenticationWithBiometrics
            context.localizedFallbackTitle = ""
        case .biometricsOnly:
            // Face ID n'est plus disponible (désactivé, retiré) : le code de l'iPhone évite de rester bloqué.
            policy = .deviceOwnerAuthentication
        case .biometricsOrPasscode:
            policy = .deviceOwnerAuthentication
        }
        do {
            let ok = try await context.evaluatePolicy(policy, localizedReason: reason)
            lastError = nil
            return ok
        } catch {
            lastError = (error as? LAError).flatMap(Self.message)
            return false
        }
    }

    func unlock() async {
        if await authenticate() { isLocked = false }
    }

    /// Activer le verrou : on vérifie d'abord que l'utilisateur sait déverrouiller.
    func enable() async -> Bool {
        guard canLock else {
            lastError = "Règle d'abord un code sur l'iPhone (Réglages › Face ID et code)."
            return false
        }
        if await authenticate(reason: "Activer le verrouillage de MyDay") {
            isEnabled = true
            return true
        }
        return false
    }

    func disable() async {
        if await authenticate(reason: "Désactiver le verrouillage de MyDay") {
            isEnabled = false
            isLocked = false
        }
    }

    private static func message(_ error: LAError) -> String? {
        switch error.code {
        case .userCancel, .appCancel, .systemCancel: return nil
        case .biometryLockout: return "Face ID est bloqué après plusieurs essais. Utilise le code de l'iPhone."
        case .biometryNotEnrolled: return "Face ID n'est pas configuré sur cet iPhone."
        case .passcodeNotSet: return "Aucun code n'est réglé sur l'iPhone."
        default: return "Déverrouillage impossible. Réessaie."
        }
    }
}
