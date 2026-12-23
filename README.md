# ComputerCraftMiners

Version 2.6.0 — Projet de Noystequee. Quarry synchronisée pour cinq tortues et un PC central sous CC: Tweaked (CraftOS 1.9).

## Installation et mise à jour

Sur les six appareils, arrêter les programmes avec Ctrl+T, puis exécuter :

```sh
update
```

Pour une nouvelle installation ou pour remplacer un ancien installateur :

```sh
wget run https://raw.githubusercontent.com/Noystequee/ComputerCraftMiners/main/install-2.6.0.lua
```

L'installateur versionné télécharge les fichiers de la révision 2.6.0 directement, sans dépendre du cache de la branche main. Les appareils affichent le numéro 2.6.0 au démarrage ou sur le tableau de bord.

L'installateur détecte le PC ou la tortue, vérifie les tailles, les sommes de contrôle et la syntaxe des scripts, puis sauvegarde les anciens fichiers. Il installe le service de démarrage automatique sur les tortues et le lance immédiatement. Les cinq tortues se connectent automatiquement au PC 11, sans commande individuelle de lancement. L'API HTTP doit être activée sur le serveur et raw.githubusercontent.com autorisé.

Mettre à jour les six appareils ensemble : le protocole radio V5 n'est pas compatible avec V4. Un ordinateur Minecraft éteint doit toujours être rallumé avant de pouvoir communiquer.

## Matériel et emplacement du chantier

- PC avancé ID 11, modem sans fil à gauche, moniteur avancé au-dessus.
- Cinq tortues mineuses munies d'une pioche à gauche et d'un modem à droite.
- Coffre de dépôt : X 607, Y 71, Z 140, accessible par le dessus.
- Toutes les tortues orientées vers l'est (+X), sur la même ligne nord-sud.
- Quatre blocs libres entre deux tortues (pas de cinq blocs).

| Tortue | ID | X | Y | Z de départ | Z de bande (largeur 30) |
|---|---:|---:|---:|---:|---:|
| T1 | 12 | 610 | 71 | 149 | 149 |
| T2 | 13 | 610 | 71 | 154 | 155 |
| T3 | 14 | 610 | 71 | 159 | 161 |
| T4 | 15 | 610 | 71 | 164 | 167 |
| T5 | 16 | 610 | 71 | 169 | 173 |

Les coordonnées physiques sont définies dans `fleet.lua` et priment sur les anciennes valeurs de `config.lua`. Ce dernier conserve les préférences de dimensions et de placement. Le mode `placement="compact"` désigne la ligne de départ espacée ci-dessus ; `placement="bandes"` suppose que les tortues sont déjà aux origines de leurs bandes.

Le trajet de surface utilise uniquement Y 72. Il n'y a plus de recherche automatique du coffre ni de calibrage par déplacement. Si le PC, le moniteur ou un autre obstacle bloque le trajet de dépôt, la tortue cherche un passage au même niveau Y72 sans casser de bloc. Le détour reste dans un rectangle de trois blocs autour du trajet, avec un maximum de 24 déplacements supplémentaires et 16 obstacles observés par tentative. Si aucune route n'est possible, la flotte se met en pause et attend REPRISE. Les tortues se positionnent à tour de rôle, puis elles minent chacune leur bande. Une seule tortue à la fois peut emprunter le trajet de dépôt.

## Premier essai : contrôle sans excavation

1. Si une mission a été interrompue, replacer les cinq tortues aux positions exactes du tableau, tournées vers l'est. Préserver leurs IDs (attribuer des labels avant de les casser).
2. Vérifier que les cinq tortues sont allumées, que le coffre est accessible, que la voie à Y72 est libre de constructions, et que chaque tortue dispose de carburant. Le slot 1 est réservé au charbon, charbon de bois ou bloc de charbon.
3. Sur le PC seulement, lancer :

```sh
quarry controle
```

4. Attendre les cinq connexions et appuyer sur **LANCER**. Confirmer le placement si demandé.
5. Les tortues rejoignent leurs bandes, vérifient le coffre à tour de rôle, déposent éventuellement leur inventaire et reviennent aux positions initiales orientées vers l'est.

Ce contrôle ne creuse pas le volume de la quarry. Il peut seulement dégager des blocs naturels dans les accès de départ ou de bande et dans le couloir de déploiement. Si un obstacle non autorisé, un manque de carburant ou un coffre inaccessible persiste, le PC met la flotte en pause et affiche le problème. Il contourne au niveau Y72 si possible, jamais en hauteur.

## Minage

Après un contrôle réussi et le retour des cinq tortues, quitter le tableau de bord avec Ctrl+T sur le PC. Les tortues restent actives.

Pour commencer petit :

```sh
quarry 10 30 6
```

Pour la zone complète :

```sh
quarry 32 30 130
```

Les paramètres sont la longueur selon X, la largeur selon Z et la profondeur sous la position initiale. La zone complète couvre X 610 à 641, Z 149 à 178, Y 70 à -59 (124 800 blocs potentiels). Chaque tortue mine une bande de six blocs de large. La synchronisation se fait à chaque couche de trois blocs, et toutes les tortues rentrent en fin de mission.

L'interface en français affiche la progression, les états, les positions calculées, le carburant et les blocages. Le bouton NOUVELLE ouvre une nouvelle mission après retour complet. Raccourcis : 1/2/3 (onglets), S (lancer/nouvelle mission), P (pause), R (reprise), H (retour), O/N (confirmer/annuler). Le retour volontaire est disponible après le déploiement complet.

## Relance et limites

- Les anciens fichiers `quarry.lock` et `quarry-worker.lock` sont automatiquement archivés au redémarrage du programme ou lors d'une mise à jour. Aucun effacement manuel requis.
- Après une interruption, le PC demande une confirmation unique avant de démarrer une autre mission. Ne confirmer qu'après avoir replacé les cinq tortues précisément au départ.
- Sans GPS, la position et l'orientation initiales ne peuvent pas être mesurées directement : elles sont calculées à partir des emplacements du tableau et des déplacements réussis. Ne pas déplacer ou tourner les tortues manuellement pendant une mission.
- Les tortues suspendent leurs mouvements en cas de perte du signal du PC. Les chunks traversés doivent rester chargés. Préférer des modems Ender si le signal ne couvre pas toute la profondeur.
- Prévoir suffisamment de carburant et une évacuation du contenu du coffre.
- Si le PC signale un blocage, consulter la fiche de la tortue puis dégager le passage avant d'appuyer sur REPRISE. Aucun déplacement de contournement en hauteur n'est autorisé ; le PC et les moniteurs ne sont jamais excavés.
- Les libellés de l'interface en jeu restent en ASCII pour la compatibilité CraftOS.

Copyright et nom du projet : Noystequee.
