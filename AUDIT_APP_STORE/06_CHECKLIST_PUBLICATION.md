# 06 · Checklist de publication — MyDay

Date : 1er décembre 2026. Légende : ✅ validé avec preuve · ⚠️ à faire / non vérifiable ici · ⛔ bloquant.

## A. Code et build

| Élément | Statut | Preuve / commentaire |
| --- | --- | --- |
| Compilation Debug (simulateur) + tests unitaires | ✅ | 50 tests sur 50 réussis (exécution n° 46612740312, commit `5f05ec0`) |
| Compilation Release (archive) | ⚠️ | Réussie jusqu'à la version 9 ; la version actuelle n'a pas pu être archivée : clé App Store Connect refusée (C1 ci-dessous) |
| Widgets compilés et embarqués | ✅ | Compilation et tests OK depuis l'ajout des widgets (exécutions du 1er déc.) |
| Manifestes de confidentialité présents dans l'app compilée | ✅ | `plutil -lint` OK pour l'app et les widgets (même exécution) |
| Aucun secret dans le dépôt public | ✅ | Recherche `git grep` (01 §3) |
| Aucune dépendance externe | ✅ | Pas de Swift Package / CocoaPods |
| Envoi TestFlight seulement à la demande | ✅ | `.github/workflows/ios.yml` (entrée `testflight`) |

## B. Actions nécessaires de ta part (dans l'ordre)

| # | Action | Où | Bloquant ? |
| --- | --- | --- | --- |
| C1 | Vérifier ou recréer la **clé App Store Connect** (accès Admin), puis remplacer les secrets GitHub `ASC_ISSUER_ID`, `ASC_KEY_ID`, `ASC_KEY_P8` | App Store Connect › Utilisateurs et accès › Intégrations ; GitHub › my-day › Settings › Secrets and variables › Actions | ⛔ |
| C2 | Créer le **groupe d'apps** `group.fr.nizar.myday` et l'activer (capacité « App Groups ») sur `fr.nizar.myday` et `fr.nizar.myday.widgets` (si la signature automatique ne l'a pas fait) | developer.apple.com › Certificates, Identifiers & Profiles › Identifiers | ⛔ si l'envoi échoue encore |
| C3 | Lancer un envoi TestFlight : GitHub › Actions › « Compiler, tester et envoyer sur TestFlight » › Run workflow › cocher **testflight** | GitHub | ⛔ (un build 1.0 est nécessaire pour soumettre) |
| C4 | Tester la version sur ton iPhone : Face ID, lien Outlook, widgets (ajout, coche d'une priorité), export, « Tout effacer » sur des données de test | iPhone | ⛔ (non testable sans appareil) |
| C5 | ✅ Coordonnées de l'éditeur fournies (Nizar Zaghdoudi, e-mail de contact) et intégrées à la politique | — | Fait |
| C6 | **Publier** les pages prêtes `docs/confidentialite.html` et `docs/support.html` : GitHub › My-day › Settings › Pages › Source « Deploy from a branch » › branche `main`, dossier `/docs` › Save. Adresses attendues : `https://nizagh.github.io/My-day/confidentialite.html` et `https://nizagh.github.io/My-day/support.html` (à vérifier dans un navigateur) | GitHub | ⛔ (URL obligatoire) |
| C7 | Renseigner dans App Store Connect : URL de confidentialité, URL de support, étiquette « **Données non collectées** », classification d'âge (4+), catégorie Productivité | App Store Connect › app › Confidentialité / Informations | ⛔ |
| C8 | Déclarer le **statut de commerçant** (DSA) pour la distribution dans l'UE | App Store Connect › Entreprise / Conformité | ⛔ pour l'UE |
| C9 | Fournir les **captures d'écran** iPhone 6,9" (au moins 3) | App Store Connect | ⛔ |
| C10 | Choisir le **nom définitif** (risque de confusion avec d'autres « MyDay ») et valider sous-titre, mots-clés et description (proposés dans 04 §7) | App Store Connect | Recommandé |
| C11 | Retirer la **Chine** de la disponibilité si tu ne fournis pas les documents demandés | App Store Connect › Tarifs et disponibilité | Selon tes pays |
| C12 | Remplir les **notes pour la revue** : « Aucun compte nécessaire. Le calendrier Outlook est facultatif (lien ICS). » | App Store Connect › Version › Informations de révision | Recommandé |

## C. Validé par l'audit (avec preuve dans le code ou les tests)

- Aucune collecte, aucun tiers, aucune IA distante, aucun compte (01 §1, 02 §1).
- Lien Outlook dans le trousseau, HTTPS seul, téléchargement limité et sans cache (01 S1, S3, S4 ; test `calendarLinkAcceptsOnlyHTTPS`).
- Widgets : contenu sensible masqué (01 S2).
- Export et effacement des données dans l'app (02 §4 ; tests `exportRoundTrip`, `exportThenEraseEverything`).
- Manifestes de confidentialité (04 §3).
- Corrections de fiabilité : tâches répétées sans doublon (test `recurringTaskNotDuplicatedWhenRechecked`), repli du verrouillage, alerte si les données ne peuvent pas être enregistrées.

## D. Non vérifiable dans cette session (pas de Mac, pas d'iPhone)

- Comportement réel sur iPhone : Face ID, widgets sur l'écran verrouillé, coche depuis un widget, téléchargement d'un vrai calendrier Outlook, hors connexion, performances avec beaucoup de données, VoiceOver.
- Tests d'interface automatisés (UI tests) : non écrits ; à ajouter si tu veux une couverture complète.

## E. Conclusion

**MyDay n'est pas encore prête pour la soumission.** Le code ne présente plus de vulnérabilité connue, mais les
points C1 à C9 sont bloquants et dépendent de toi (comptes Apple et GitHub, coordonnées, URL publiques, captures,
tests sur iPhone).
