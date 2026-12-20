> L'app s'appelle Immerseal depuis le 19 décembre 2026. Cette analyse date d'avant et garde le nom Bokeh.

# Bokeh — analyse complète

## Ce qu'est le projet

Une app macOS personnelle qui remplace Opal pour tenir un engagement : bloquer des apps et des sites, et ne pouvoir les débloquer qu'avec l'accord d'un proche, qui répond OUI, OUI15 ou NON par Messages. Pas de serveur, pas de compte, pas d'API Screen Time, pas de compte développeur Apple.

La règle centrale : **ajouter un blocage est libre, le retirer demande une pause accordée**.

## Comment ça tient

| Couche | Rôle | Quand elle agit |
|---|---|---|
| `AppBlocker` | Ferme les apps bloquées et affiche une fenêtre d'explication | Bokeh ouvert |
| `WebBlocker` | Redirige les onglets Safari, Chrome, Brave, Edge, Arc par AppleScript | Bokeh ouvert |
| Service système (root) | Réécrit `/etc/hosts` et ferme les apps, toutes les 2 s | Toujours, même Bokeh quitté |
| `ApprovalService` | Envoie la demande et lit la réponse dans `chat.db` | Demande en attente |
| `QuitGuard` | 30 s d'attente avant de quitter | À la fermeture de l'app |

`RulesStore` est la source de vérité (`state.json`) et écrit les deux fichiers de règles que lit le service système.

## Points forts

- Architecture simple, sans dépendance, environ 3 000 lignes.
- Le blocage survit à la fermeture de l'app grâce au service système.
- Le service système valide ce qu'il lit (domaines, dossiers d'apps) avant d'agir en root.
- Les minuteurs ne tournent que lorsqu'ils servent.
- Le choix d'un humain comme arbitre est plus fort qu'un simple minuteur.

## Corrigé dans cette version

| Problème | Conséquence |
|---|---|
| Messages et Réglages Système pouvaient être bloqués | Plus aucun moyen de demander une pause ou d'accorder une autorisation |
| Se déclarer soi-même comme proche | Auto-approbation (fermé par le profil local) |
| Un « ok » écrit dans un groupe comptait comme réponse | Déblocage non voulu |
| Un seul « OUI » acceptait toutes les demandes en attente d'un proche | Pause plus large que prévu |
| Bokeh retenait l'extinction et le redémarrage du Mac | Le Mac ne s'éteignait pas |
| `state.json` illisible : les règles étaient réécrites vides | Tout se débloquait |
| « Aujourd'hui » restait figé sur la veille | Statistiques fausses |
| « Jusqu'à minuit » se désélectionnait avec le temps | Durée imprévisible |
| La confirmation de blocage ne pouvait pas s'afficher pendant l'accueil | Premier blocage impossible depuis la liste |
| Une app désinstallée disparaissait de la liste | Règle impossible à retirer |
| La liste d'apps montrait des utilitaires internes de macOS | Liste illisible |
| Brouillon ouvert dans Messages annoncé comme « envoyé » | Attente d'une réponse qui ne viendrait pas |
| La fenêtre « app bloquée » ne présélectionnait pas l'app | Étape de plus |

## Ce qui reste fragile (non corrigé)

Par ordre d'importance :

1. **Les fichiers de règles sont modifiables sans mot de passe** (`/Users/Shared/Rempart`). Bokeh quitté, les vider désactive la protection permanente.
2. **Supprimer `state.json` remet l'app à zéro**, donc débloque tout.
3. **Le script d'installation lancé en root se trouve dans une app que ton compte peut modifier.** Un logiciel malveillant pourrait le remplacer avant que tu saisisses ton mot de passe. Correctif possible : app appartenant à `root`.
4. **`/etc/hosts` ne couvre que le domaine, `www`, `m` et `mobile`.** Le DNS chiffré du navigateur ou le relais privé iCloud peuvent le contourner. Firefox ne dépend que de cette couche.
5. **L'AppleScript tourne sur le fil principal toutes les 1,5 s** : un navigateur figé peut figer Bokeh, et cela consomme de l'énergie.
6. **Fermeture forcée des apps** : un document non enregistré peut être perdu.
7. **« OK » compte comme un accord**, même suivi d'une question (« Ok, c'est quoi ? »).
8. **Le profil est déclaratif** : une deuxième adresse non déclarée peut servir de proche.
9. **Aucune voie d'urgence** si le proche ne répond pas.
10. **Aucun test dans le dépôt.**

## Pistes de suite

1. Protéger les fichiers de règles et l'état (écriture réservée au service système). C'est le plus gros gain.
2. Détecter automatiquement tes propres adresses Messages, en complément du profil.
3. Voie « urgence » : demande marquée urgente avec relance.
4. Sortir l'AppleScript du fil principal.
5. Ajouter des tests au dépôt pour la lecture des réponses et le profil.
