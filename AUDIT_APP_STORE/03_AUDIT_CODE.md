# 03 · Audit du code et de l'architecture — MyDay

Date : 1er décembre 2026 · ~8 000 lignes Swift (app, widgets, tests)

## 1. Architecture

| Domaine | Constat |
| --- | --- |
| Découpage | `App` (navigation), `Core` (formats, verrouillage, trousseau, journal), `DesignSystem`, `Models` (SwiftData), `Persistence` (`PlannerStore`, export), `SchedulingEngine` (moteur pur, sans SwiftUI ni SwiftData), `Features/*` (écrans), `Integrations` (Outlook ICS, widgets), `Shared` (app + widgets), `MyDayWidgets`. Séparation claire. |
| Moteur de planification | Indépendant de l'interface, entièrement testé (placement, réajustement, recommandations, saisie en français, budget, radar, lecture ICS). |
| Données | Source unique `PlannerStore` (`@MainActor @Observable`) ; les écrans n'écrivent jamais directement en base. |
| Concurrence | Swift 6, vérification stricte complète ; travail lourd (lecture ICS) hors du fil principal (`Task.detached`). |
| Configurations | Debug (tests sur simulateur) et Release (archive signée) générées par XcodeGen depuis `project.yml` ; pas de variables d'environnement ni de serveurs différents à gérer (pas de backend). |
| Dépendances | **Aucune** dépendance externe. Intégration continue : `actions/checkout@v5`, XcodeGen (Homebrew). |

## 2. Problèmes trouvés et corrections

| # | Gravité | Problème | Correction |
| --- | --- | --- | --- |
| C1 | Moyen | Si la base de données ne s'ouvrait pas, l'app passait en mémoire **sans prévenir** : tout était perdu à la fermeture. | Alerte claire à l'utilisateur (`isStorageTemporary`). |
| C2 | Moyen | Les échecs d'enregistrement étaient silencieux. | Alerte « Enregistrement impossible » (`saveFailed`) + journal privé. |
| C3 | Moyen | Tâche répétée cochée, décochée puis recochée : **doublon** de la prochaine occurrence. | Vérification avant création ; test `recurringTaskNotDuplicatedWhenRechecked`. |
| C4 | Moyen | « Face ID uniquement » + Face ID retiré de l'iPhone : app **impossible à ouvrir**. | Repli sur le code de l'iPhone. |
| C5 | Faible | Onglet Clients : la journée était recalculée pour chaque client affiché (lent avec beaucoup de clients). | Calcul unique par affichage. |
| C6 | Faible | Version 0.1.0 différente de la version 1.0 créée dans App Store Connect. | `MARKETING_VERSION` = 1.0. |
| C7 | Faible | `try!` sur la base de secours en mémoire. | Conservé : ne peut échouer qu'en cas de panne grave du système ; documenté. |
| C8 | — | Sécurité et confidentialité | Voir 01 (S1 à S9). |

## 3. Points vérifiés sans défaut

- Pas de `fatalError`, pas de conversion forcée (`as!`) dans l'app ; les `!` restants sont protégés par un filtre
  préalable (`deadline != nil`) ou portent sur un fuseau constant (`UTC`).
- Boucles du moteur et de la lecture ICS bornées.
- Navigation : une seule source (`AppRouter`) ; feuilles enchaînées avec délai pour éviter les conflits SwiftUI.
- Cycle de vie : actualisation de l'heure toutes les 30 s, verrouillage et actualisation Outlook au retour dans l'app,
  publication des widgets à chaque modification des données et à la mise en arrière-plan.
- Compatibilité : iOS 26 minimum (API Liquid Glass, onglets, widgets interactifs).

## 4. Tests

### Exécutés (GitHub Actions, macOS 15, Xcode le plus récent, simulateur iPhone, configuration Debug)

Résultat de la dernière exécution (commit `5f05ec0`, exécution n° 46612740312) :

```
✔ Test run with 50 tests in 7 suites passed after 1.305 seconds.
** TEST SUCCEEDED **
MyDay.app/PrivacyInfo.xcprivacy: OK
MyDay.app/PlugIns/MyDayWidgets.appex/PrivacyInfo.xcprivacy: OK
```

| Suite | Contenu |
| --- | --- |
| `SchedulerTests` (15) | placement, rendez-vous et tâches fixes, échéances, trajets, fenêtres, dépendances, journée pleine |
| `AdjusterTests` (5) | exemple du cahier des charges (rendez-vous prolongé), raisons, reports, réorganisation |
| `RecommenderTests` (5) | « Maintenant » : tâche en cours, rendez-vous en cours, créneau libre |
| `CaptureParserTests` (7) | phrases en français (jour, heure, durée, priorité, moment) |
| `ICSParserTests` (5) | calendrier Outlook : fuseaux Windows, séries, exceptions, modifications, annulations, journée entière |
| `BudgetTests` (5) | solde du jour, découvert, priorités, radar, relevé |
| `SecurityAndDataTests` (8) | lien HTTPS seul, calculs des widgets, compatibilité du résumé, export/import JSON, 3 priorités max, export puis effacement complet, répétition sans doublon, jours ouvrés |

### Compilation Release

Archive Release réussie pour les versions 6 à 9 (envoyées sur TestFlight). La version actuelle n'a pas été archivée :
l'authentification de la clé App Store Connect a échoué (voir 04 §6) ; l'envoi est maintenant manuel.

### Non exécutés, et pourquoi

| Test | Raison |
| --- | --- |
| Tests d'interface (UI tests) | Non écrits ; pas d'iPhone dans la session. Recommandés avant une large diffusion. |
| Face ID réel, widgets sur l'écran verrouillé, coche depuis un widget | Nécessitent un iPhone physique (simulateur insuffisant pour Face ID et l'écran verrouillé). |
| Téléchargement d'un vrai calendrier Outlook, hors connexion, erreurs réseau | Pas d'accès à ton calendrier ; la lecture est testée sur un calendrier inventé au format Outlook. |
| Performances avec beaucoup de données | Pas d'appareil ; le calcul le plus coûteux (onglet Clients) a été optimisé. |
| Authentification, synchronisation, suppression de compte | **Sans objet** : MyDay n'a ni compte ni synchronisation. |
