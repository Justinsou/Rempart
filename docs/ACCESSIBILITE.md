# Accessibilité de l'app iPhone

Audit fait le 21 décembre 2026, en même temps que la refonte des écrans. Référence : WCAG 2.1 AA et les règles d'Apple sur l'accessibilité.

## Ce qui était déjà bien

- « Réduire les animations » est respecté partout (`Motion`, `NimbusView`, transitions).
- Nimbus a un libellé VoiceOver qui dit son humeur.
- Les messages de la barre du bas (« YouTube est bloqué ») sont annoncés.
- Les boutons d'action font au moins 44 points de haut.
- Le compte à rebours de la pause a un libellé, une valeur lisible et le trait « change souvent ».
- Les couleurs de fond sont assez sombres pour du texte blanc ; les notes sont à 85 % de blanc, pas au gris d'iOS.

## Ce qui a été corrigé

| Problème | Où | Correction |
|---|---|---|
| Les grands titres n'étaient pas des titres pour VoiceOver | Tous les écrans | `bigTitle()` et les titres de section ajoutent le trait « en-tête » : on peut sauter de titre en titre. |
| Le compte à rebours ne grandissait pas avec le texte | Accueil | Taille en `@ScaledMetric`, elle suit la taille de texte choisie. |
| Un changement de situation ne se disait pas | Toute l'app | L'app annonce « Pause accordée », « Demande envoyée », « Le blocage est en place ». |
| Changer l'ordre des proches demandait un glisser-déposer | Proches | L'ordre n'existe plus : on choisit le proche à chaque demande, par des boutons. |
| Les choix (durée, proche, montant) ne disaient pas lequel était choisi | Pauses, Contribution, Onboarding | Trait « sélectionné » sur le choix actif ; un proche pas encore prêt est désactivé et dit pourquoi. |
| La raison de la pause n'avait pas d'indice | Pauses | Libellé « Pourquoi cette pause ? » et indice « Obligatoire ». Sous le bouton, une phrase dit ce qui manque. |
| Le geste « maintenir pour s'engager » est impossible avec VoiceOver ou le Contrôle de sélection | Onboarding | Une activation suffit avec ces outils ; l'indice explique ce que le geste verrouille. |
| Le cercle animé des proches | Proches | Rotation, flottement, onde et points s'arrêtent avec « Réduire les animations ». Chaque proche est un bouton avec son état en valeur. |
| La carte de don se fermait par un petit X sans nom | Accueil | X de 44 points, libellé « Fermer », indice « Range cette carte pour un mois ». |
| L'écran de blocage sombre, texte blanc sur prune | Écran de blocage | Fond clair, texte encre : contraste plus fort. Un seul bouton, donc rien à chercher. |
| Les icônes décoratives étaient lues | Réglages, Proches, Relier un appareil | Masquées pour VoiceOver ; les avatars aussi, le prénom est lu à côté. |
| Le scan du code QR ne disait rien | Relier un appareil | Trois étapes lisibles avant la caméra ; « Mac relié » est annoncé. |

## Ce qui reste à vérifier sur un vrai iPhone

- Toute l'app avec VoiceOver, de l'onboarding à une pause accordée.
- La taille de texte la plus grande (Accessibilité > Affichage et taille du texte) : les écrans défilent, mais le cercle des proches garde une taille fixe.
- « Augmenter le contraste » : les fonds en verre (12 % de blanc) pourraient être un peu plus opaques dans ce mode.
- L'écran de blocage avec VoiceOver : son contenu est dessiné par iOS, l'app ne contrôle que les textes.
