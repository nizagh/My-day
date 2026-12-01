# 02 · Audit RGPD et confidentialité — MyDay

Date : 1er décembre 2026

## 1. Principe constaté

MyDay **ne transmet aucune donnée à l'éditeur ni à un tiers choisi par l'éditeur** : pas de compte, pas de serveur,
pas d'analytics, pas de publicité, pas d'IA distante. Toutes les données sont créées et conservées **sur l'iPhone de
l'utilisateur**. La seule connexion réseau est le téléchargement, à la demande de l'utilisateur, de son propre
calendrier Outlook publié (lien ICS qu'il fournit).

Conséquence : pour les données qui restent sur l'appareil, l'éditeur n'y a jamais accès. Le traitement se fait sous
le contrôle exclusif de l'utilisateur. Les principes du RGPD (minimisation, protection dès la conception,
confidentialité par défaut, droits) sont tout de même appliqués et documentés ci-dessous.

## 2. Cartographie des données

| Donnée | Nature | Finalité | Base légale proposée (si l'éditeur était responsable) | Conservation | Lieu | Tiers |
| --- | --- | --- | --- | --- | --- | --- |
| Prénom (facultatif) | Identité | Salutation à l'accueil | Exécution du service demandé (art. 6.1.b) | Jusqu'à modification ou « Tout effacer » | iPhone (`UserDefaults`) | Aucun |
| Tâches (titre, notes, durée, dates, priorité, catégorie, répétition, temps passé, client rattaché) | Organisation du travail | Planifier la journée | Art. 6.1.b | Jusqu'à suppression par l'utilisateur | iPhone (SwiftData) | Aucun |
| Rendez-vous saisis (titre, horaires, trajet, notes, client) | Agenda | Planifier autour des rendez-vous | Art. 6.1.b | Jusqu'à suppression | iPhone (SwiftData) | Aucun |
| Rendez-vous importés d'Outlook (titre, horaires) | Agenda | Planifier autour du calendrier existant | Art. 6.1.b | Fenêtre de 14 jours passés à 90 jours à venir, remplacés à chaque actualisation ; supprimés avec le lien | iPhone (SwiftData) | Microsoft (source, voir §3) |
| Lien ICS du calendrier | Secret d'accès | Télécharger le calendrier | Art. 6.1.b | Jusqu'à « Retirer le lien » ou « Tout effacer » | iPhone (trousseau, cet appareil uniquement) | Envoyé seulement à l'adresse du lien (Microsoft) |
| Clients (nom d'entreprise, notes, dernier contact, délai de relance, favori) | Relation professionnelle | Portefeuille, relances | Art. 6.1.b | Jusqu'à suppression | iPhone (SwiftData) | Aucun |
| Réglages (journée type, jours travaillés, verrouillage) | Préférences | Calcul du planning, sécurité | Art. 6.1.b | Jusqu'à modification | iPhone (`UserDefaults`) | Aucun |
| Résumé pour les widgets (blocs du jour, titres, clients, priorités) | Dérivé | Afficher les widgets | Art. 6.1.b | Remplacé à chaque modification ; effacé par « Tout effacer » | iPhone (groupe d'apps) | Aucun |
| Face ID | Biométrie | Déverrouiller l'app | — | — | **Jamais accessible à l'app** (géré par iOS) | Aucun |
| Localisation, contacts, photos, micro, santé | — | — | **Non collectés** | — | — | — |
| Analytics, diagnostics | — | — | **Non collectés par l'app** (les rapports de plantage Apple ne sont partagés que si l'utilisateur l'accepte dans les réglages d'iOS) | — | — | — |

**Données de tiers** : les notes et titres saisis peuvent contenir des noms de personnes (interlocuteurs). L'app ne
le demande pas ; les libellés invitent à saisir des noms d'entreprises. Ces données restent sur l'iPhone.

## 3. Sous-traitants et transferts internationaux

- **Aucun sous-traitant de l'éditeur.**
- **Microsoft** (si l'utilisateur ajoute un lien Outlook) : l'iPhone appelle directement le serveur indiqué dans le
  lien (en général `outlook.office365.com`), en HTTPS. Microsoft reçoit l'adresse IP et la requête, comme pour toute
  consultation du calendrier. C'est le service de l'utilisateur (ou de son employeur) : les garanties de transfert
  hors UE relèvent du contrat entre l'utilisateur ou son entreprise et Microsoft (frontière des données de l'UE de
  Microsoft, clauses contractuelles types). MyDay n'envoie aucune autre donnée.
- **Apple** : hébergement des sauvegardes iCloud si l'utilisateur les active (hors du contrôle de l'app).

## 4. Droits des utilisateurs (implémentés dans l'app)

| Droit | Où | Statut |
| --- | --- | --- |
| Accès / portabilité (art. 15, 20) | Réglages › Mes données › **Exporter mes données** (fichier JSON lisible) | **Implémenté** (testé : `exportThenEraseEverything`, `exportRoundTrip`) |
| Rectification (art. 16) | Modification directe de chaque tâche, rendez-vous, client, réglage | Implémenté |
| Effacement (art. 17) | Suppression unitaire + Réglages › Mes données › **Tout effacer** (tâches, rendez-vous, clients, prénom, journée type, lien Outlook, résumé des widgets) | **Implémenté** (testé) |
| Retrait du consentement | Sans objet : aucun traitement fondé sur le consentement. Le lien Outlook peut être retiré à tout moment. | — |
| Suppression de compte | Sans objet : pas de compte. Désinstaller l'app supprime aussi toutes ses données. | — |
| Information | Réglages (texte « MyDay n'a ni compte, ni serveur… ») + politique de confidentialité (05) | Politique à publier (voir 06) |

## 5. Protection dès la conception / par défaut

- Aucune donnée demandée à l'installation ; le prénom est facultatif.
- Aucune autorisation iOS demandée (ni calendrier Apple, ni localisation, ni notifications, ni photos).
- Verrouillage Face ID disponible ; masquage dans le sélecteur d'apps activé par défaut quand le verrouillage est actif.
- Widgets : contenu sensible masqué sur l'écran verrouillé.
- Secret (lien ICS) dans le trousseau, non sauvegardé.

## 6. Actions restantes

1. **Publier la politique de confidentialité** (05) à une adresse publique et compléter les coordonnées de l'éditeur.
2. Indiquer dans App Store Connect « Données non collectées » (voir 04), cohérent avec ce qui précède.
3. Si un jour un compte, une synchronisation ou une IA distante sont ajoutés : refaire cette cartographie, prévoir
   suppression de compte dans l'app, registre des traitements et contrats de sous-traitance.
