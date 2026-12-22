# ComputerCraftMiners

Version 2.4.0 - Projet de Noystequee. Quarry synchronisee avec cinq tortues et un ordinateur central sous CC: Tweaked (CraftOS 1.9).

## Installation

Sur chaque ordinateur et chaque tortue, depuis le terminal Minecraft :

```sh
wget run https://raw.githubusercontent.com/Noystequee/ComputerCraftMiners/main/install.lua
```

Si votre version de wget ne propose pas run :

```sh
wget https://raw.githubusercontent.com/Noystequee/ComputerCraftMiners/main/install.lua install
install
```

L'installateur reconnait le type d'appareil et telecharge uniquement les programmes necessaires. Il verifie la taille, l'integrite et la syntaxe des scripts avant de remplacer les fichiers. Les anciens fichiers sont sauvegardes avec l'extension .bak.

L'API HTTP doit etre activee et raw.githubusercontent.com autorise dans la configuration du serveur.

## Materiel et placement

- Un ordinateur avance, modem sans fil a gauche, moniteur avance au-dessus (3 x 2 blocs conseille).
- Cinq tortues mineuses, pioche a gauche et modem a droite.
- Modems Ender conseilles pour une communication jusqu'au fond.
- Coffre de depot en X 607, Y 71, Z 140, avec une evacuation automatique de son contenu.
- Trajet aerien nominal a Y 76 (5 blocs au-dessus du depart), avec contournement par le haut jusqu'a 8 blocs supplementaires. Les colonnes de depot et d'acces doivent rester libres de constructions.

Toutes les tortues doivent regarder vers l'est (+X). Avec le placement compact par defaut, placez-les directement collees entre elles sur une ligne nord-sud. T1 doit etre celle le plus au nord (Z le plus petit).

| Tortue | ID ordinateur | X | Y | Z |
|---|---:|---:|---:|---:|
| 1 | 12 | 616 | 71 | 136 |
| 2 | 13 | 616 | 71 | 137 |
| 3 | 14 | 616 | 71 | 138 |
| 4 | 15 | 616 | 71 | 139 |
| 5 | 16 | 616 | 71 | 140 |

Les cinq tortues se deploient automatiquement en commencant par T5, puis T4, T3, T2 et T1. Chacune survole d'abord la position connue du coffre, puis le recherche dans une petite zone et calibre sa position sur ce repere physique. Elles utilisent le trajet aerien une a la fois. Elles montent pour contourner les obstacles horizontaux, et retirent les blocs naturels dans leurs colonnes verticales d'acces (terre, herbe, sable, gravier, pierre, feuilles). Elles ne creusent pas horizontalement hors quarry et ne detruisent pas les blocs proteges. Le minage ne commence qu'une fois toutes les bandes rejointes. En mode 30 blocs de large, les origines de bande sont Z 136, 142, 148, 154 et 160. Elles reviennent aux positions compactes initiales en fin de mission.

Zone complete : 32 x 30 x 130 blocs, du niveau Y 70 a Y -59. 124 800 blocs potentiels. La profondeur compte les blocs sous la position initiale.

## Demarrage automatique

L'identification est definie dans `fleet.lua` : PC 11, tortues 12 a 16 (T1 a T5 dans cet ordre). Le PC refuse les identites non attribuees.

1. Installer ou mettre a jour les six appareils une fois. Sur les tortues, l'installateur lance immediatement le service et ajoute un fichier dans `/startup/` pour les futurs demarrages. Aucun mouvement n'est autorise avant le lancement d'une mission.
2. Sur le PC, executer `quarry 10 30 6` pour le premier essai.
3. Verifier que les cinq tortues apparaissent en ligne. Mettre du charbon, du charbon de bois ou des blocs de charbon dans le slot 1 et precharger le carburant.
4. Appuyer sur LANCER. Apres le retour complet, les tortues se reconnectent automatiquement.
5. Le bouton NOUVELLE ouvre une nouvelle mission, puis LANCER la demarre. Choisir la grande zone dans l'onglet Configuration.

Un ordinateur Minecraft eteint ne peut pas etre allume a distance par Rednet sans fil : il doit etre allume pour que son service demarre. Pour reprendre apres un arret volontaire du service, executer `worker` ou redemarrer la tortue. Ctrl+T permet d'interrompre le service et d'acceder au terminal lorsqu'aucune mission n'est active.

L'interface propose trois onglets : vue generale, flotte et configuration. On peut consulter les fiches des tortues en les touchant, et choisir la zone de test ou la grande zone avant le lancement. Le retour final demande une confirmation.

Raccourcis PC : 1/2/3 (onglets), S (lancer/nouvelle mission), P (pause), R (reprise), H (retour), O/N (confirmer/annuler).

## Configuration et mise a jour

Modifier `/config.lua` sur l'ordinateur pour changer le point de depart, le coffre et les dimensions. Le coffre doit etre au meme niveau Y que le depart, en dehors de la quarry. Le mode `placement="compact"` est le mode par defaut, meme avec l'ancien config.lua. Pour un placement manuel directement dans les bandes, utiliser `placement="bandes"` et respecter les origines calculees. On peut aussi passer les dimensions au lancement : `quarry 32 30 130`.

Pour mettre a jour une installation, apres avoir arrete les programmes (idealement apres le retour complet) :

```sh
update
```

Les anciens fichiers .lock sont automatiquement archives en .bak, et une confirmation unique de repositionnement est affichee sur le PC si necessaire. Les journaux ne sont pas un GPS : les tortues doivent etre aux positions connues avant de confirmer. La configuration personnelle du PC est preservee. Les identifiants sont synchronises depuis fleet.lua. Mettre a jour les six appareils ensemble avant une nouvelle mission. Sur une tortue inactive, Ctrl+T puis update; le service se relance tout seul. Les fichiers de sauvegarde du service sont stockes hors du dossier startup pour ne jamais etre executes au demarrage.

## Securite et limites

- Le PC repartit la zone en cinq bandes et synchronise la fin des couches.
- Une seule tortue a la fois peut utiliser le coffre.
- Les tortues suspendent les mouvements si le signal radio est perdu.
- Les chunks du chantier doivent rester charges.
- Le coffre doit etre vide en continu. Le programme attend s'il ne peut plus deposer.
- Il n'y a pas de reprise automatique d'une mission apres un redemarrage brutal sans GPS. Les journaux quarry.lock et quarry-worker.lock sont automatiquement archives et une confirmation de placement est requise. Ne confirmer que lorsque les cinq tortues sont aux positions connues.
- En mode compact, un changement de largeur ne modifie pas les positions de depart physiques, mais modifie les bandes. En mode bandes, il faut repositionner les tortues.
- Le placement est calcule sans GPS : verifier les positions et l'orientation reelles avant le lancement.
- Durant le deploiement, seul PAUSE est disponible; attendre la fin du deploiement avant de demander le retour.
- Le protocole radio V4 necessite la mise a jour de tous les appareils.
- Les libelles du jeu sont en francais ASCII pour la compatibilite CraftOS.

## Recuperation apres un blocage

1. Mettre le PC en pause. Arreter les six programmes avec Ctrl+T.
2. Identifier et labelliser les tortues avant de les casser; les placer aux cinq positions compactes du tableau, orientees vers l'est.
3. Avec la version 2.4, la relance ou la mise a jour archive les anciens fichiers lock. Si l'ancienne commande update refuse le lock, lancer une fois directement : `wget run https://raw.githubusercontent.com/Noystequee/ComputerCraftMiners/main/install.lua`.
4. Relancer le PC; confirmer que les tortues sont revenues approximativement aux positions de depart (dans la tolerance de calibration, vers l'est), puis lancer un test.

### Navigation sans GPS

Sans constellation GPS ni autre capteur de position, l'API turtle ne sait pas localiser un bloc absolu ni connaitre son orientation initiale. Le coffre commun sert donc de repere physique : chaque tortue le cherche dans un rayon horizontal de 2 blocs et corrige son decalage vertical jusqu'a 4 blocs (options anchorRadius et anchorHeightRange dans config.lua). Le coffre doit etre unique dans cette zone, a ses coordonnees configurees, et accessible depuis le dessus. Les tortues doivent partir approximativement aux positions indiquees et regarder vers l'est. Elles enregistrent leur point de depart corrige et y reviennent. Si le repere est absent ou hors du rayon, la tortue s'arrete plutot que de miner avec des coordonnees fausses. Les deplacements ulterieurs sont suivis et les obstacles ordinaires sont geres automatiquement. L'interface affiche la direction du mouvement bloque, le bloc detecte et la cible calculee, notamment lorsque le passage est bloque par une construction ou un obstacle invisible.

Copyright et nom du projet : Noystequee.
