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
- Chaque proche a 10 minutes pour répondre, puis la demande passe au suivant. Elle expire après 30 minutes.
- Une pause dure au moins 15 minutes : c'est le minimum d'iOS.
- Hors pause, on peut ajouter un blocage, pas en retirer.
- Si iOS refuse de programmer la fin d'une pause, la pause ne s'ouvre pas.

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
