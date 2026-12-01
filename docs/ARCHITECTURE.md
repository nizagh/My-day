# MyDay — produit, architecture et feuille de route

> « Ta journée, adaptée intelligemment à ta vie. »

## 1. Le produit en une phrase

MyDay n'est ni une liste de tâches ni un calendrier. C'est un **planificateur qui s'adapte** : il place les tâches
dans les créneaux libres, entre les rendez-vous fixes, et quand la journée dérape (retard, urgence, annulation),
il **propose** un nouveau planning et **explique pourquoi**. L'utilisateur valide toujours les changements importants.

Principes :

- **Réduire la charge mentale** : une seule recommandation claire (« Et maintenant ? ») plutôt que des listes.
- **Ne jamais déplacer en silence** un rendez-vous fixe ou un engagement important.
- **Toujours expliquer** une proposition (« Pourquoi ces choix »).
- **Honnêteté** : le moteur est fait de règles ; on ne parle pas d'IA tant qu'il n'y en a pas.
- **Utile sans aucune autorisation** (calendrier, localisation et notifications sont facultatifs).

## 2. Choix techniques

| Sujet | Choix | Pourquoi |
| --- | --- | --- |
| Langage, interface | Swift 6 (concurrence stricte), SwiftUI | Demandé ; natif. |
| iOS minimum | **iOS 26** | Liquid Glass natif (`glassEffect`, barre d'onglets), dernières API SwiftData, App Intents et WidgetKit. Tous les iPhone qui reçoivent iOS 26 (iPhone 11 et plus récents) sont couverts. |
| Données locales | SwiftData | Natif, prévu pour une synchro iCloud (CloudKit) plus tard. |
| Projet Xcode | XcodeGen (`project.yml`) | Pas de Mac : le projet est généré à chaque compilation. |
| Compilation, TestFlight | GitHub Actions (`.github/workflows/ios.yml`) | Pas de Mac : compile, teste, signe (clé App Store Connect) et envoie sur TestFlight à chaque envoi sur `main`. |
| Tests | Swift Testing | Natif, tests du moteur de planification. |
| Dépendances externes | **Aucune** | Tout est fait avec les frameworks d'Apple. |

## 3. Architecture

MVVM, injection de dépendances par l'environnement SwiftUI, et un **moteur de planification indépendant de
l'interface** (pur Swift, sans SwiftUI ni SwiftData, entièrement testable).

```
MyDay/
  App/                 Point d'entrée, navigation, conteneur de dépendances
  Core/                Outils communs (dates, heures de travail, haptique, Face ID)
  DesignSystem/        Couleurs, typographie, espacements, composants, règles d'animation
  Models/              Modèles SwiftData (Task, Event, Preferences, Profile…)
  Persistence/         Conteneur SwiftData, dépôts (repositories), migrations
  SchedulingEngine/    Moteur pur : créneaux libres, placement, conflits, réajustement, explications
  Features/
    Today/             Accueil + « Et maintenant ? »
    Tasks/             Liste, création, édition
    Calendar/          Planning du jour / de la semaine (frise)
    QuickCapture/      Saisie rapide, langage naturel, dictée
    Statistics/        Mon temps + bilan du soir
    Settings/          Heures de travail, préférences, autorisations
  Notifications/       Notifications locales
  Integrations/        EventKit (calendrier), App Intents (Siri), partage
MyDayWidgets/          (phase 4) Widgets écran d'accueil et écran verrouillé
MyDayTests/            Tests du moteur et des règles
```

### Le moteur de planification

Entrées (valeurs simples, sans dépendance à l'interface) :

- tâches : durée estimée, priorité, échéance, fixe / flexible, dépendances, fenêtre préférée (« après le travail ») ;
- événements fixes (calendrier Apple ou saisis dans MyDay), avec marge de trajet si connue ;
- préférences : heures de travail, pauses, jours travaillés, heure actuelle.

Sorties :

- `Schedule` : liste de blocs placés, tâches non placées (et pourquoi) ;
- `Conflict` : chevauchements, surcharge d'une période ;
- `Proposal` : différences avec le planning actuel (`moved`, `shortened`, `postponed`) + **raisons lisibles**.

Règles (dans l'ordre) : 1. les événements fixes ne bougent jamais ; 2. échéance la plus proche d'abord ;
3. priorité ; 4. respecter les dépendances ; 5. tenir dans les heures de travail et les fenêtres préférées ;
6. garder les marges de trajet ; 7. en cas de manque de place, reporter d'abord les tâches sans échéance et de
faible priorité.

Une interface `Recommender` (protocole) permettra de brancher plus tard un service d'IA **facultatif**, sans
réécrire le moteur.

### Offre gratuite / Premium

Un `Entitlements` (protocole) dit ce qui est débloqué. Phase 1 à 3 : tout est gratuit, sans paiement. StoreKit 2
sera branché plus tard derrière ce même protocole.

## 4. Périmètre de la première version (MVP)

1. **Aujourd'hui** : salutation et date, avancement, prochain rendez-vous, « Et maintenant ? » avec sa raison,
   3 priorités, temps libre, échéances proches.
2. **Tâches** : créer, modifier, terminer, supprimer ; durée, priorité, échéance, fixe / flexible, répétition.
3. **Planning du jour** : frise avec rendez-vous, tâches placées, temps libre, ligne de l'heure, périodes surchargées.
4. **Moteur** : placement automatique, conflits, bouton « Réorganiser ».
5. **Journée ajustée** : proposition avant / après, raisons, Appliquer / Modifier / Garder l'ancien.
6. **Saisie rapide** : phrase en français (« acheter du lait demain après le travail »), interprétation affichée et
   corrigeable avant l'enregistrement, dictée.
7. **Bilan du soir** : fait / pas fait, replanifier en un geste, aperçu de demain.
8. **Réglages** : heures de travail, jours travaillés, autorisations.

Ensuite : calendrier Apple, notifications, widgets, Siri, Face ID, partage, photos jointes, profils, iCloud.

## 5. Navigation

Barre d'onglets native (Liquid Glass) : **Aujourd'hui · Planning · Tâches · Mon temps**, et un bouton **+**
(saisie rapide) toujours accessible. Le bilan du soir s'ouvre depuis une notification ou l'onglet Mon temps.
Les propositions de réajustement s'ouvrent en feuille (sheet) par-dessus l'écran en cours.

Maquettes validées : artifact « MyDay · maquettes », page « Version 2 (sombre) » (5 écrans).

## 6. Feuille de route

| Phase | Contenu | État |
| --- | --- | --- |
| 1. Fondations | Dépôt, projet XcodeGen + Xcode Cloud, architecture, maquettes, design system, navigation | fait |
| 2. MVP | Modèles SwiftData, Aujourd'hui, tâches, frise, moteur de base + tests | fait (compilé, tests OK, build 6 sur TestFlight) |
| 3. Adaptation | Propositions expliquées, validation, réorganisation, saisie rapide en français | fait |
| 4. iOS natif | Face ID et calendrier Outlook (ICS) faits ; notifications, widgets, Siri / Raccourcis, partage, photo jointe à faire | en cours |
| 5. Qualité | Tests UI, accessibilité, performances, cas limites, finitions, mode clair à valider | à faire |

## 7. Ce qui est en place (30 nov. 2026)

- **Design system** (`DesignSystem/`) : couleurs claires et sombres (`DS.Palette`), espacements, rayons, règles
  d'animation, typographie serif italique (New York) pour les titres et Dynamic Type partout ; composants
  `ScreenBackground`, `ScreenTitle`, `CapsuleIcon` (pastille en verre teinté), `CheckBox`, `GoldButtonStyle`,
  `PillButtonStyle`, `FloatingAddButton`, `dsCard`, `ValueChip`. Liquid Glass d'iOS 26 : barre d'onglets (native)
  et carte « Et maintenant ? » (`glassEffect`).
- **Moteur** (`SchedulingEngine/`) : `Scheduler` (placement), `Adjuster` (propositions avec raisons, jamais de
  déplacement silencieux), `RuleRecommender` (« Et maintenant ? », protocole `Recommender` pour une IA future),
  `CaptureParser` (phrases en français). Tests : `MyDayTests/`.
- **Données** (`Models/`, `Persistence/PlannerStore.swift`) : `PlanTask`, `PlanEvent` (SwiftData, compatibles
  CloudKit), réglages dans `UserDefaults`.
- **Écrans** : Aujourd'hui, Planning (semaine, réorganiser, rendez-vous), Tâches, Mon temps, et les feuilles
  Saisie rapide, Journée ajustée, Bilan du soir, Modifier une tâche / un rendez-vous, Réglages.
- **Offre Premium** : `Core/Entitlements.swift` (tout ouvert pour l'instant, StoreKit 2 plus tard).

Règle d'adaptation : une nouvelle tâche est placée sans demander (rien n'est déplacé) ; tout déplacement ou report
d'une tâche déjà prévue passe par la feuille « Journée ajustée », où l'utilisateur accepte ou refuse.

## 8. Version « solde et clients » (1er déc. 2026, maquettes A+C validées)

- **Positionnement** : le planning des pros qui gèrent des clients (consultants, indépendants, commerciaux).
- **Thème unique** (`DesignSystem/Theme.swift`) : fond noir (ivoire en clair), police système, gros chiffres fins,
  une couleur par client (`DS.Palette.clients`), menthe = positif (temps libre), corail = négatif (découvert, retard).
  Plus de doré ni de serif.
- **Onglets** : Solde · Planning · Tâches · Clients · Relevé.
- **Solde** (`Features/Today/BalanceView.swift`) : « Il te reste 2 h 40, dont 1 h 15 promises à Leroy », barre du
  jour par client, 3 priorités du jour, « Maintenant », relevé du jour. Calcul : `SchedulingEngine/Budget.swift`
  (`BudgetCalculator` : passé + réservé + libre = journée ; solde = libre − tâches sans place).
- **Clients** : modèle `PlanClient` ; radar (`ClientAttention.score`, centre = urgent) ; fiche ; relance après N jours.
  Les rendez-vous Outlook sont rattachés au client dont le nom est dans le titre.
- **Relevé** : semaine par client (prévu / passé, dépassements expliqués, « Copier pour facturer »), et la journée
  heure par heure. Temps passé = Commencer → Terminé (`PlanTask.actualMinutes`) ; prolongations de rendez-vous
  (`PlanEvent.extendedMinutes`).
- **Le point du jour** (`BriefView`) : la « une » du matin / du soir, dans le thème de l'app.
- **Outlook** (`Integrations/ICSParser.swift`, `CalendarFeed.swift`) : lien ICS publié, lu sur l'iPhone (séries,
  exceptions, modifications, annulations, fuseaux Windows) ; rendez-vous en lecture seule (`source = "ics"`).
- **Face ID** (`Core/AppLock.swift`) : Face ID puis code, ou Face ID seul ; délai de reverrouillage ; masquage dans
  le sélecteur d'apps.

## 9. Navigation par glissement (1er déc. 2026, demande de Nizar)

- Les 5 pages sont dans un défilement horizontal paginé (`RootView.pager`) : un glissement à gauche ou à droite change
  de page, la page suit le doigt. Barre d'onglets en verre personnalisée (`GlassTabBar`, `glassEffect`).
- Réglages dans un panneau latéral (`RootView`, `router.isDrawerOpen`) : il sort en tirant depuis le bord gauche
  (bande de 22 pt), se ferme par un toucher ou un glissement vers la gauche en dehors (ou sur le panneau).
  Aussi ouvert par le rond doré de l'accueil.
- Dans une fiche client, le défilement des pages et le bord gauche sont désactivés (le glissement sert au retour).
- Les glissements sur les lignes de la liste Tâches (supprimer, demain) sont remplacés par l'appui long
  (même actions), pour ne pas entrer en conflit avec le glissement entre les pages.

## 10. Widgets (1er déc. 2026, maquettes « Widgets » validées)

- Cible `MyDayWidgets` (extension WidgetKit) + dossier `Shared/` compilé dans l'app et les widgets.
- Groupe d'apps `group.fr.nizar.myday` : l'app y dépose un résumé (`WidgetSnapshot` : blocs du jour, créneaux libres,
  minutes sans place, 3 priorités, relances) via `Integrations/WidgetPublisher.swift` à chaque changement de données ;
  les widgets recalculent le solde toutes les 15 minutes jusqu'à la fin de la journée.
- Widgets : Solde (petit), Mes 3 priorités (moyen, coche interactive `ToggleFocusIntent`), écran verrouillé
  (au-dessus de l'heure, rond, rectangle). Une coche faite dans le widget est enregistrée par l'app à son ouverture
  (`SharedStore.pendingToggles`).
