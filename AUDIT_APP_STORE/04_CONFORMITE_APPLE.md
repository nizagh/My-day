# 04 · Conformité Apple App Store — MyDay

Date : 1er décembre 2026 · Références : App Store Review Guidelines, exigences « Privacy manifest » et
« Required Reason APIs » d'Apple.

## 1. Configuration technique

| Contrôle | Valeur | Statut |
| --- | --- | --- |
| Identifiant de l'app | `fr.nizar.myday` | OK (créé dans le portail développeur) |
| Identifiant des widgets | `fr.nizar.myday.widgets` | À créer/valider par la signature automatique (voir §6) |
| Groupe d'apps | `group.fr.nizar.myday` (app + widgets) | **À créer dans le portail** si la signature automatique ne le fait pas (voir §6) |
| Version (`MARKETING_VERSION`) | **1.0** (alignée sur la version créée dans App Store Connect ; était 0.1.0) | Corrigé |
| Numéro de build | Numéro d'exécution GitHub, toujours croissant | OK |
| iOS minimum | 26.0 (Liquid Glass, API récentes) | Choix assumé : seuls les iPhone sous iOS 26 peuvent installer l'app |
| Appareils | iPhone uniquement, portrait | OK |
| Langue | Français | OK |
| Compilation Release / signature | Archive Release + export « app-store-connect » via clé API (signature automatique) | Fonctionnait jusqu'à la version 9 ; **échec d'authentification de la clé le 1er déc.** (voir §6) |
| Chiffrement à l'export | `ITSAppUsesNonExemptEncryption = NO` (HTTPS du système uniquement) | OK |
| App Transport Security | Valeurs par défaut, aucune exception | OK |
| Icône | 1024 × 1024, sans transparence | OK |

## 2. Autorisations iOS et descriptions

| Autorisation | Utilisée ? | Description |
| --- | --- | --- |
| Face ID (`NSFaceIDUsageDescription`) | Oui | « Face ID protège l'accès à MyDay. » |
| Calendrier, rappels, contacts, localisation, photos, micro, caméra, notifications, suivi publicitaire | **Non** | Aucune demande, aucune description nécessaire |

## 3. Privacy Manifest et Required Reason APIs

| Cible | Fichier | Contenu |
| --- | --- | --- |
| App | `MyDay/Resources/PrivacyInfo.xcprivacy` | Pas de suivi ; aucune donnée collectée ; `UserDefaults` : raisons **CA92.1** (réglages propres à l'app) et **1C8F.1** (groupe d'apps partagé avec les widgets) |
| Widgets | `MyDayWidgets/PrivacyInfo.xcprivacy` | Pas de suivi ; aucune donnée collectée ; `UserDefaults` : **1C8F.1** |

Autres « Required Reason APIs » recherchées dans le code : horodatage de fichiers, heure de démarrage du système,
espace disque, clavier actif → **non utilisées**. Le calcul de dates utilise `Date`/`Calendar` (non concernés).

Vérification automatique : l'intégration continue contrôle que les deux manifestes sont bien présents dans l'app
compilée (`plutil -lint`).

## 4. App Privacy (étiquette « Confidentialité » d'App Store Connect)

Réponse conforme au code : **« Données non collectées »**.

Justification : Apple considère comme « collectées » les données transmises hors de l'appareil et accessibles au
développeur ou à ses partenaires. MyDay n'envoie rien à l'éditeur ni à des partenaires ; le téléchargement du
calendrier se fait directement entre l'iPhone et le service Outlook de l'utilisateur.

## 5. Règles de la revue

| Règle | Statut |
| --- | --- |
| 1.5 / 2.1 Informations de contact et app complète | URL de support à fournir ; l'app est fonctionnelle sans compte ni serveur |
| 2.3 Métadonnées exactes | Fiche proposée en §7 sans promesse inexacte (pas d'« IA ») |
| 4.1 Imitation | Nom « MyDay » utilisé par d'autres apps : risque de confusion, pas de rejet attendu mais nom distinctif conseillé |
| 4.2 Fonctionnalité minimale | OK (app native complète) |
| 5.1.1 Confidentialité | Politique de confidentialité **à publier** (URL obligatoire) ; pas de collecte ; aucun accès inutile |
| 5.1.1(v) Suppression de compte | Sans objet (pas de compte) |
| 4.8 Connexion avec Apple | Sans objet (aucune connexion tierce) |
| 3.1 Achats intégrés | Aucun (architecture `Entitlements` prête, non exposée) |
| Widgets | Interactifs (App Intent), pas de contenu trompeur |
| Statut de « commerçant » (DSA, distribution dans l'UE) | **À déclarer** dans App Store Connect (commerçant ou non ; si commerçant, adresse, téléphone et e-mail publics) |

## 6. Problèmes bloquants à régler côté Apple

1. **Clé App Store Connect refusée** (« Authentication failed ») lors de la dernière signature : la clé a peut-être
   été révoquée ou le secret GitHub modifié. Vérifier la clé dans App Store Connect › Utilisateurs et accès ›
   Intégrations ; au besoin en créer une nouvelle (accès Admin) et remplacer les 3 secrets GitHub.
2. **Groupe d'apps** : dans developer.apple.com › Identifiers › App Groups, créer `group.fr.nizar.myday` ; puis
   activer « App Groups » (avec ce groupe) sur les identifiants `fr.nizar.myday` et `fr.nizar.myday.widgets`
   (créer ce dernier s'il n'existe pas). La signature automatique peut le faire seule ; à vérifier au prochain envoi.
3. **Captures d'écran** iPhone 6,9 pouces (obligatoires) : à produire (voir 06).
4. **URL de confidentialité et de support** : à publier (voir 06).

## 7. Proposition de fiche App Store (à valider)

- **Nom** : « MyDay – Planning » (actuel). Conseil : un nom plus distinctif avant publication.
- **Sous-titre** (30 caractères max) : « Ta journée, ton temps, tes clients » (34) → proposition courte : « Temps, priorités et clients » (28).
- **Catégorie** : Productivité (secondaire : Économie).
- **Mots-clés** (100 caractères max) : `planning,agenda,tâches,priorités,clients,consultant,freelance,outlook,temps,journée,relance,widget`
- **Description** (extrait) : « MyDay te dit combien de temps il te reste aujourd'hui et à qui il est promis. Choisis
  tes 3 priorités, ajoute une tâche d'une phrase (« appeler Dupont demain à 14 h »), et MyDay lui trouve une place
  entre tes rendez-vous. Quand ta journée dérape, MyDay propose un nouveau planning et explique pourquoi : tu
  acceptes ou tu refuses. Portefeuille clients avec radar des relances, relevé du temps passé par client, calendrier
  Outlook par lien ICS, widgets, verrouillage Face ID. Sans compte, sans publicité : tes données restent sur ton iPhone. »
- **Âge** : 4+ (aucun contenu sensible).
