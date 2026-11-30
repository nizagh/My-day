# MyDay — consignes pour Claude

MyDay est une app iPhone native (SwiftUI, iOS 26+) de planification adaptative, créée par Nizar pour l'App Store.
**Toujours répondre en français**, simplement : Nizar n'est pas développeur.

- Produit, architecture et feuille de route : `docs/ARCHITECTURE.md` (à tenir à jour à chaque phase).
- Pas de Mac ni de compilateur Swift dans la session : relire le code avec soin. Xcode Cloud compile à chaque envoi
  sur `main` (`ci_scripts/ci_post_clone.sh` génère le projet depuis `project.yml`) ; si ça échoue, Nizar envoie une
  capture de l'erreur.
- Aucune dépendance externe. Le moteur de planification (`MyDay/SchedulingEngine`) n'importe ni SwiftUI ni SwiftData
  et a ses tests dans `MyDayTests`.
- Jamais de fausse fonctionnalité, de bouton sans action ni de chiffres inventés. Ne pas parler d'IA pour des règles.
- Avant un changement de design : maquette d'abord. Ne changer que ce qui est demandé.
- Messages de commit en français.
