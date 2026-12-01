# 01 · Audit de sécurité — MyDay

Date : 1er décembre 2026 · Version auditée : 1.0 (dépôt `nizagh/my-day`, branche `main`)

## 1. Périmètre réellement présent

Vérifié dans le code (recherche de `URLSession`, `URL(string`, `http`, SDK, clés, `Supabase`, `Auth`, `Keychain`) :

| Élément | Présent ? | Constat |
| --- | --- | --- |
| Serveur / backend / API propre | **Non** | Aucun appel vers un serveur de l'éditeur. |
| Supabase (RLS, Storage, Edge Functions) | **Non** | Aucune dépendance ni appel Supabase dans MyDay. Points RLS : sans objet. |
| Compte utilisateur, mot de passe, session, jeton | **Non** | Aucune authentification distante. |
| Rôles / autorisations multi-utilisateurs | **Non** | App mono-utilisateur, données locales. |
| Service d'IA / API externe avec clé | **Non** | Moteur à règles local. Aucune clé d'API dans le code. |
| Analytics, publicité, crash reporting tiers | **Non** | Aucun SDK. |
| Dépendances externes (Swift Package Manager, CocoaPods) | **Non** | Uniquement les frameworks d'Apple. |
| Connexion réseau | **Oui, une seule** | Téléchargement du calendrier Outlook publié (lien ICS fourni par l'utilisateur). |
| Données locales | **Oui** | SwiftData (tâches, rendez-vous, clients), UserDefaults (réglages), trousseau (lien ICS), groupe d'apps (résumé pour les widgets). |
| Verrouillage | **Oui** | Face ID / code via LocalAuthentication. |

## 2. Vulnérabilités identifiées et corrections

| # | Gravité | Problème | Correction | Fichiers |
| --- | --- | --- | --- | --- |
| S1 | **Élevé** | Le lien ICS (secret : quiconque le possède lit tout le calendrier) était stocké en clair dans `UserDefaults` (fichier plist, inclus dans les sauvegardes). | Stocké dans le **trousseau iOS** (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` : jamais sauvegardé ni transféré vers un autre appareil). Migration automatique de l'ancienne valeur puis suppression. | `Core/SecureStore.swift`, `Integrations/CalendarFeed.swift` |
| S2 | **Élevé** | Les widgets affichaient titres de rendez-vous, tâches et noms de clients sur l'écran verrouillé, même avec le verrouillage Face ID de l'app activé. | `privacySensitive()` sur tous les textes sensibles (masqués quand l'iPhone est verrouillé, selon le réglage iOS) et **masquage systématique** quand le verrouillage de l'app est actif (`hideDetails`). | `Shared/WidgetSnapshot.swift`, `MyDayWidgets/MyDayWidgets.swift`, `Integrations/WidgetPublisher.swift`, `App/RootView.swift` |
| S3 | Moyen | Le lien pouvait être en `http://` (non chiffré). | **HTTPS obligatoire** (`webcal://` converti en `https://`). App Transport Security reste à ses valeurs par défaut (aucune exception). | `Integrations/CalendarFeed.swift` |
| S4 | Moyen | Téléchargement sans limite de taille, mis en cache disque par `URLSession.shared`. | Session **éphémère** (aucun cache disque), délai de 30 s, **limite de 15 Mo**. | `Integrations/CalendarFeed.swift` |
| S5 | Moyen | Intégration continue : envoi automatique sur TestFlight à chaque modification d'un dépôt public ; la clé App Store Connect n'était pas effacée en cas d'échec. | Envoi **uniquement à la demande** (case « testflight ») ; `trap` + `umask 077` sur la clé ; `permissions: contents: read` ; `actions/checkout@v5`. | `.github/workflows/ios.yml` |
| S6 | Faible | Message d'erreur réseau affichant le texte système de l'erreur. | Message générique, sans détail technique. | `Integrations/CalendarFeed.swift` |
| S7 | Faible | Journaux `print()` avec le détail des erreurs de base de données. | `os.Logger` avec détails marqués **privés**. | `Core/Log.swift`, `App/MyDayApp.swift`, `Persistence/PlannerStore.swift` |
| S8 | Faible | Fichiers de la base avec la protection iOS par défaut. | Dossier et base en **`completeUnlessOpen`** (chiffrés quand l'iPhone est verrouillé, sauf fichier déjà ouvert). | `App/MyDayApp.swift` |
| S9 | Moyen (disponibilité) | « Face ID uniquement » : si Face ID est retiré de l'iPhone, l'app devenait impossible à ouvrir. | Repli sur le code de l'iPhone quand la biométrie n'est plus disponible. | `Core/AppLock.swift` |

## 3. Points vérifiés sans défaut

- **Injections** : aucune requête SQL en texte (SwiftData, requêtes typées `#Predicate`) ; expressions régulières constantes ; le contenu ICS (non fiable) n'est jamais exécuté, jamais ouvert comme lien, seulement affiché comme texte ; boucles de lecture bornées (`guardCount < 2000`).
- **Secrets dans le dépôt public** : aucun mot de passe, jeton ou clé (`git grep` sur password, secret, token, api key, private key). L'identifiant d'équipe Apple (`DEVELOPMENT_TEAM`) n'est pas un secret.
- **Clé App Store Connect** : uniquement dans les secrets GitHub, jamais dans le code ni dans l'app.
- **Biométrie** : l'app ne voit jamais les données biométriques (gérées par iOS) ; description `NSFaceIDUsageDescription` présente.
- **Concurrence** : Swift 6 en mode strict (`SWIFT_STRICT_CONCURRENCY: complete`), compilation sans erreur.

## 4. Risques résiduels

| Risque | Niveau | Explication / mesure possible |
| --- | --- | --- |
| Résumé des widgets (titres, clients) stocké dans le groupe d'apps avec la protection iOS par défaut | Faible | Nécessaire pour que les widgets fonctionnent iPhone verrouillé. Masqué à l'affichage (S2). Si le verrouillage Face ID est activé, les titres restent écrits dans le résumé mais ne s'affichent pas. |
| Données non chiffrées par l'app elle-même | Faible | Protégées par le chiffrement matériel d'iOS (S8). Un chiffrement applicatif supplémentaire n'apporterait pas de protection réelle sans secret distinct. |
| Le verrouillage Face ID protège l'interface, pas les fichiers | Faible | Les fichiers sont protégés par iOS quand l'iPhone est verrouillé. |
| Sauvegardes iCloud / ordinateur incluent la base | Faible | Normal sur iOS ; chiffrées par Apple (et de bout en bout avec la « Protection avancée des données »). Le lien ICS en est exclu (S1). |
| Le lien ICS est un secret porteur côté Microsoft | Moyen (hors app) | S'il fuit ailleurs, l'utilisateur doit le réinitialiser dans Outlook (« Réinitialiser les liens »). À mentionner dans l'aide. |
| XcodeGen installé en dernière version (Homebrew) dans l'intégration continue | Faible | Paquets Homebrew signés ; épingler une version si besoin. |
| `ci_scripts/ci_post_clone.sh` (Xcode Cloud) n'est plus utilisé | Faible | Sans effet tant qu'Xcode Cloud n'est pas branché ; conservé pour un retour possible. |
