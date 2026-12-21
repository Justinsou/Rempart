# App iPhone

Ouvrir `Rempart.xcodeproj`. Le nom affiché se change à un seul endroit : [Config/Nom.xcconfig](Config/Nom.xcconfig). Les identifiants `com.rempart.app…` ne changent pas.

| Dossier | Contenu |
|---|---|
| `Core` | Les règles : proches, délais, demandes, pauses. Sans Apple, testées dans `Tests` |
| `Shared` | Ce que l'app et les extensions partagent : données, blocage, dessin de Nimbus |
| `App` | Les écrans |
| `ShieldConfiguration` | L'écran affiché à la place d'une app bloquée |
| `ShieldAction` | Ses deux boutons |
| `DeviceActivityMonitor` | Remet le blocage à la fin d'une pause, même app fermée |

`NimbusArt.swift` et `SiteCatalog.swift` viennent du dossier de l'app Mac : une modification touche les deux apps.

## Règles en place

- Trois proches au maximum. Un nouveau proche est disponible après 1 h.
- Une demande va à un seul proche, avec une raison obligatoire. Sans réponse en 30 minutes, elle expire : on la refait à quelqu'un d'autre.
- Une pause dure au moins 15 minutes : c'est le minimum d'iOS.
- Hors pause, on peut ajouter un blocage, pas en retirer.
- On peut rebloquer avant la fin d'une pause, sans l'accord de personne.
- Si iOS refuse de programmer la fin d'une pause, la pause ne s'ouvre pas.

## Contribution volontaire

L'app est gratuite et une contribution ne débloque rien. Trois achats intégrés uniques et deux abonnements mensuels, dans `App/TipStore.swift` :

| Identifiant | Type | Prix prévu |
|---|---|---|
| `com.rempart.app.contribution.petite` | Consommable | 2,99 $ |
| `com.rempart.app.contribution.moyenne` | Consommable | 5,99 $ |
| `com.rempart.app.contribution.grande` | Consommable | 12,99 $ |
| `com.rempart.app.contribution.mensuelle` | Abonnement, 1 mois, groupe « Soutien », niveau 2 | 1,99 $ |
| `com.rempart.app.contribution.mensuelle.super` | Abonnement, 1 mois, groupe « Soutien », niveau 1 | 4,99 $ |

- Le prix affiché vient toujours d'Apple. [Config/Contribution.storekit](Config/Contribution.storekit) sert seulement aux essais lancés depuis Xcode, sans vrai paiement.
- Dans Réglages → Soutenir Immerseal, en tout temps. L'accueil le propose après un jour, jamais sur l'écran de blocage. « Plus tard » attend deux semaines, et une contribution arrête les rappels.
- « Une fois » est choisi d'avance. « Chaque mois » n'apparaît que si Apple fournit au moins un abonnement : sans lui, l'app garde les montants uniques.
- Risque : la règle 3.1.2(a) d'Apple demande qu'un abonnement apporte une valeur continue. Un soutien qui ne débloque rien peut être refusé. Dans ce cas, ne pas soumettre l'abonnement ; rien à changer dans le code.
- Avant la mise en ligne, créer les quatre produits dans App Store Connect avec ces identifiants exacts, signer le contrat « Apps payantes » et mettre l'adresse de la politique de confidentialité dans `AppLinks.privacy` (`App/SupportView.swift`) : Apple l'exige à côté d'un abonnement.
- L'app Mac ouvre une page web : mettre son adresse dans `CONTRIBUTION_URL`, au début de `scripts/build-app.sh`.

## Essayer sur un vrai iPhone

1. Xcode → Settings → Accounts : ajouter le compte développeur.
2. Brancher l'iPhone, activer le mode développeur dans Réglages → Confidentialité et sécurité.
3. Choisir l'iPhone en haut de Xcode, puis ▶.
4. Donner l'accès à Temps d'écran, bloquer une app, l'ouvrir : l'écran de Nimbus doit apparaître.
5. Dans Pauses, la section Démo répond à la place du proche. Fermer l'app et attendre la fin de la pause : le blocage doit revenir seul.

La section Démo n'existe que dans la version de développement.

## Pas encore fait

- Envoi réel aux proches, compte et synchronisation : `PauseGateway` dans `App/AppStore.swift` attend Firebase. D'ici là, la version Release refuse d'envoyer une demande.
- Sites ajoutés par adresse : iOS affiche son propre message, pas l'écran de Nimbus.
- iOS permet toujours de retirer l'accès à Temps d'écran dans Réglages ou de supprimer l'app. L'app affiche alors « Blocage inactif ».

## Serveur (Firebase)

Le compte, les invitations et les demandes aux proches passent par Firebase, sans SDK (`App/Cloud.swift`). Pour les activer, copier `Config/Firebase.exemple.xcconfig` en `Config/Firebase.xcconfig` et le remplir. Ce fichier n'est jamais commité. Sans lui, l'app se compile sans compte : en Debug, on répond à la place du proche dans l'app.

Les règles du serveur et les pages du proche sont dans `web/` : `firebase deploy` depuis ce dossier.
