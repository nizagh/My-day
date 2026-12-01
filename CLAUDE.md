# MyDay — consignes pour Claude

MyDay est une app iPhone native (SwiftUI, iOS 26+) de planification adaptative, créée par Nizar pour l'App Store.
**Toujours répondre en français**, simplement : Nizar n'est pas développeur.

- Produit, architecture et feuille de route : `docs/ARCHITECTURE.md` (à tenir à jour à chaque phase).
- Pas de Mac (ni chez Nizar, ni dans la session). **GitHub Actions** (`.github/workflows/ios.yml`, Mac `macos-15`,
  dépôt public donc gratuit) compile et lance les tests à chaque envoi sur `main`. **L'envoi sur TestFlight se fait
  uniquement à la demande de Nizar** (Run workflow › case « testflight »), avec la clé App Store Connect rangée dans
  les secrets du dépôt (`ASC_ISSUER_ID`, `ASC_KEY_ID`, `ASC_KEY_P8`). Ne jamais lancer cet envoi sans son accord.
  Lire le résultat soi-même : `gh api repos/nizagh/my-day/actions/runs` puis les annotations du job
  (`check-runs/{job}/annotations`). Le projet Xcode est généré par XcodeGen depuis `project.yml`.
- Audit App Store du 1er déc. 2026 : dossier `AUDIT_APP_STORE/` (sécurité, RGPD, code, Apple, politique de
  confidentialité, checklist). Le tenir à jour si une donnée, un réseau ou une autorisation est ajouté.
- Dépôt **public** : ne jamais y mettre de secret ni de donnée personnelle. Seule exception, voulue par Nizar :
  son nom et son e-mail de contact dans les pages publiques `docs/confidentialite.html` et `docs/support.html`
  (générées depuis `AUDIT_APP_STORE/05_POLITIQUE_CONFIDENTIALITE.md`).
- Aucune dépendance externe. Le moteur de planification (`MyDay/SchedulingEngine`) n'importe ni SwiftUI ni SwiftData
  et a ses tests dans `MyDayTests`.
- Jamais de fausse fonctionnalité, de bouton sans action ni de chiffres inventés. Ne pas parler d'IA pour des règles.
- Avant un changement de design : maquette d'abord. Ne changer que ce qui est demandé.
- **Garder l'accent doré** (`DS.Palette.gold` : boutons principaux, bouton +, sélection, cases cochées). Ne jamais
  changer une couleur ou un thème validé sans le demander à Nizar d'abord.
- Messages de commit en français.
