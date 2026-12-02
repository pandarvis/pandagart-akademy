# Pandagart Akademy

Jeu de gestion d’une cité magique. Le solo est enregistré sur l’appareil. La vallée privée héberge deux cités alliées sur votre réseau, sur une carte hexagonale commune enregistrée côté serveur.

## Jouer sur Windows

Ouvrez `build/Pandagart.exe`. La fenêtre Windows reprend le format iPhone en portrait. Depuis un clone du dépôt, importez `project.godot` dans Godot 4.7.2 standard et appuyez sur **F5**. Pour créer l’exécutable, installez les modèles d’export de cette version puis lancez le préréglage **Windows**.

1. Faites glisser la carte pour explorer la cité 3D. Zoomez avec deux doigts ou la molette. **Recentrer** ramène au cadrage initial.
2. Touchez le bâtiment de l’académie, puis **Améliorer**. Ses niveaux lèvent la brume sur sept parcelles urbaines et quatre terrains de récolte. Touchez une parcelle dégagée pour choisir parmi les bâtiments de son quartier. Il y a quinze types au total.
3. Dans l’académie, **Héros** permet de former puis choisir le chef de troupe. **Unités** permet de recruter des gardes, des arcanistes et des éclaireurs.
4. Ouvrez **Marché** pour comparer Clairval et Cendrecime. Une vente au départ vous permet de gagner vos premiers écus. Les achats ou ventes arrivent par caravane au prix convenu.
5. Dans **Expéditions**, choisissez un repaire et engagez un héros avec les unités formées à l’académie. Les armées frappent quand leur jauge d’initiative est pleine. Vous pouvez envoyer les unités en réserve pendant la bataille. Les survivants réintègrent l’armée, les blessés rejoignent la population et la victoire livre le butin.
6. Touchez le bois ou les herbes pour voir leur production et rejoindre la futaie ou la serre. **Suivre** ramène à la prochaine activité. À la réouverture du solo, **Voir le bilan** présente ce qui s’est produit pendant l’absence.
7. Ouvrez **Territoires** pour parcourir la carte hexagonale. **Vue d’ensemble** montre les régions éloignées. Les points dorés indiquent les cases accessibles depuis vos villes. En solo, touchez le Bois des Lanternes, choisissez **Rattacher à Pandagart**, puis construisez une scierie. Un fortin au Col des Veilleurs peut couvrir la scierie voisine.
8. Rattachez les Prés du Gué et construisez une **Maison du prévôt** pour fonder un bourg. Sa fiche indique sa population, ses réserves et sa spécialité. Envoyez des vivres quand les réserves baissent ou développez une ferme pour le bourg. Avec la spécialité **Recherche**, les habitants accélèrent la cartographie runique que vous financez à l’académie.

En solo, les productions, les chantiers, les formations, les voyages et les batailles rattrapent le temps écoulé à la réouverture. Les coûts et durées actuels servent aux essais. Le plan et les premiers chiffres de progression figurent dans la [feuille de route](docs/roadmap/2026-11-30-pandagart.md).

## Héberger deux cités sur le Mac mini

Copiez le projet Godot sur le Mac mini et ouvrez un terminal dans son dossier. Choisissez deux codes distincts d’au moins six caractères et attribuez-en un à chaque cité. Avec Godot installé dans Applications, lancez le serveur avec les deux variables ci-dessous.

```bash
export PANDAGART_CITE_1='remplacer-par-votre-premier-code'
export PANDAGART_CITE_2='remplacer-par-votre-second-code'
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . -- --serve
```

Quand le terminal indique « vallée prête », laissez-le ouvert. Sur chaque appareil connecté au même réseau domestique, ouvrez **Territoires → Jouer à deux**, choisissez **Cité 1 · Pandagart** ou **Cité 2 · Lunargent** et renseignez l’adresse IP locale du Mac et le code associé. Le serveur écoute sur le port UDP 24422. Les sauvegardes du serveur se trouvent dans le sous-dossier `vallee` des données utilisateur Godot du Mac mini.

Les deux joueurs parcourent la même carte hexagonale dans **Territoires**. Les terres de Pandagart sont dorées, celles de Lunargent sont vert jade et les cités du jeu sont mauves. Chaque joueur peut consulter les terres de son alliée et gérer ses propres cases et bourgs depuis leurs fiches. **Votre vallée** affiche les marches ennemies et les sièges chez l’alliée, avec un accès à la campagne. **Voir l’activité de la vallée** donne accès aux recherches, fondations de bourgs et livraisons récentes de l’alliée. Ouvrez **Envoyer une caravane** depuis cette fiche ou depuis un bourg allié pour livrer jusqu’à 100 unités à la capitale ou des vivres à un bourg. **Caravanes en route** indique les trajets envoyés et entrants.

Le **Projet de la semaine** est facultatif. Chaque cité peut contribuer à son heure en livrant au moins 20 vivres à un bourg allié ou en menant une expédition commune à la victoire. La semaine commence le lundi à 0 h UTC selon l’horloge du serveur. Deux contributions valent une mention dans chacune des chroniques.

Après la première connexion réussie, l’app mémorise la vallée et la rejoint automatiquement au lancement et au retour au premier plan. Au démarrage, l’écran affiche la cité attendue, avec **Réessayer**, **Corriger la connexion** et **Jouer en solo**. Après une coupure, l’app espace les essais de 1, 2, 5, 10 puis 30 secondes et recharge l’état complet dès que le serveur répond. L’indicateur affiche **En ligne**, **Reconnexion…** ou **Hors ligne** avec l’heure du dernier état reçu. Un refus de code, de siège ou de version affiche le motif et arrête les essais. Pour oublier la connexion, ouvrez **Territoires → Votre vallée → Changer de vallée / se déconnecter**. [Reconnexion sur iPhone](docs/ios.md#5-reconnexion-et-changement-de-vallée)

Clairval et le Val-du-Cerf rejoignent le Cercle de l’Aube, entre lumière et bois enchantés. Cendrecime et Brumelac relèvent du Pacte des Cendres, entre cendres et brumes. Haut-Regain et Silexbourg représentent les royaumes humains, entre terres agricoles et ateliers. Chaque cité garde sa spécialité tant que les gisements exploités dégagent un surplus, qui alimente son marché. Elle rattache au plus une case libre par jour, jusqu’à 18 en plus de sa capitale, en privilégiant les essences à huit cases ou moins. Les cités qui visent la même case le même jour sont départagées par coordonnées axiales croissantes. Un différend sur une essence laisse un grief. La production et les fortifications du siège réduisent la menace. Les mêmes règles s’appliquent en solo et en vallée, y compris au retour d’une absence.

Les prix et le réapprovisionnement d’un comptoir suivent les gisements que le royaume exploite sur la carte. La conquête de sa capitale ferme le comptoir et le retire des destinations du marché. Les caravanes déjà parties honorent leur contrat une seule fois à l’échéance, au prix convenu au départ.

Le serveur écrit `carte-vallee.json` au format `SAVE_VERSION` (actuellement v5) et lit aussi les versions 1 à 4. Une écriture atomique enregistre la carte (`map`), les deux cités (`worlds`), les caravanes (`exchange`) et les reçus d’ordres (`requests`). Les clients et le serveur utilisent le même `PROTOCOL` (actuellement 7). Les deux constantes sont définies dans [valley_session.gd](scripts/valley_session.gd).

L’ordre réseau `send_order("caravane", [destination, cargo, request_id])` débite la capitale du siège authentifié dès le départ. `destination` est l’identifiant hexagonal `q:r` de la capitale ou d’un bourg de l’alliée. `cargo` associe des clés de `world.resources` à des quantités de type `int` strictement positives, avec un plafond de 100 unités au total. Un bourg accepte uniquement `vivres`. Le trajet dure 68 secondes plus 9 secondes par case de distance hexagonale entre la capitale de départ et la destination. Le serveur livre aussi quand le destinataire est hors ligne et inscrit l’arrivée dans les deux chroniques.

### Ordres de guerre

En vallée, utilisez `send_order("guerre", paramètres)`. En solo, les mêmes paramètres passent par `Actions.perform(world, "guerre", paramètres)`. Les cases utilisent les coordonnées `q:r`. `unités` associe les identifiants de troupes formées à leurs effectifs entiers. Une armée de départ engage le héros sélectionné et les effectifs demandés. Les renforts engagent uniquement les troupes.

| Paramètres | Action et champs de réponse supplémentaires |
| --- | --- |
| `["envoyer", cible, unités]` | Départ de la capitale vers un repaire ou une case bot. `arrival_at` indique l’arrivée prévue. |
| `["inviter", cible, unités]` | Réserve la première armée pour une expédition commune en vallée. L’invitation expire à `expires_at` et rend les réserves si elle expire. |
| `["rejoindre", war_id, unités]` | L’alliée engage sa propre armée. Chacune part de sa capitale. `arrival_at` est l’arrivée de la dernière armée. L’armée de tête fournit le contexte de combat commun. |
| `["renfort", war_id, unités]` | Déploie des troupes vers un siège actif qui vise votre cité ou votre alliée. L’arrivée est prévue à `arrival_at`. Une armée alliée rejoint la bataille depuis une case limitrophe accessible. |
| `["evacuer", war_id]` | Le défenseur évacue une seule fois la case assiégée. `evacuation` contient `tile`, `buildings_lost` et `residents_saved` par cité. Les travailleurs retrouvent une place libre dans la population et les résidents de la case rejoignent leur cité. |

Une réponse contient `ok` et `message`. En cas de succès, elle contient aussi `war_id`. En vallée, elle est fournie dans `updated.order`. `snapshot.wars` est un dictionnaire indexé par `war_id` avec les campagnes auxquelles le siège participe, les invitations qui lui sont destinées et les campagnes bots qui visent un des deux alliés. En solo, la même vue est accessible dans `Territory.state(world)["wars"]`. Chaque campagne expose `status`, `target`, `lead`, `defender`, `invited`, `marches`, `reinforcements`, `returns`, `battle`, `attacked_tiles`, `zone`, `result`, `evacuation` et `finished_at`. Chaque trajet indique sa provenance, son héros éventuel, son chemin, sa position et `arrival_at`. Les dates sont exprimées en secondes Unix. Le bilan `battle.forces` répartit les effectifs et les pertes par provenance.

Les armées des joueurs peuvent traverser les terres de l’alliée et contournent les cases ennemies intermédiaires. Le défenseur déploie les troupes disponibles de son siège pour la cité qui possède la case. Les blessés rejoignent leur cité et les survivants redeviennent disponibles à leur retour. La cité de tête reçoit la case conquise. La prise d’une capitale ennemie libère les autres terres de ce royaume.

Cendrecime a une agressivité de 0,65. Les autres cités bots démarrent à 0,12. À chaque échéance quotidienne, un bot peut choisir une seule exploitation frontalière et lancer un assaut si sa menace atteint 0,30. Le tirage dépend du bot et de la date, avec une probabilité de 1 % multipliée par la menace et 30 jours de repos après un départ. Le niveau de production et les fortifications abaissent cette menace. Un siège traite le temps de combat 24 fois plus lentement que les expéditions indépendantes et peut durer jusqu’à 72 heures. L’invitation commune reste ouverte 24 heures. Les durées et les effectifs se règlent dans `war_map.gd`, `war_march.gd`, `war_siege.gd` et `bot_cities.gd`.

Le client génère `request_id`, une chaîne de 1 à 64 caractères contenant au moins un caractère autre qu’un blanc. Il réutilise cet identifiant pour réessayer la même demande. `updated` transmet `order.ok`, `order.message` et `order.request_id` lorsque l’identifiant a pu être lu. Un succès inclut `order.due_at`, l’heure Unix de livraison. Un identifiant déjà enregistré par ce siège renvoie la réponse initiale, y compris après reconnexion ou après livraison. Une erreur d’écriture annule la demande et permet de réessayer avec le même identifiant.

Chaque `snapshot.caravans` contient les trajets en cours du siège, envoyés et reçus. Une entrée contient `request_id`, `from_seat` et `to_seat` (1 ou 2), `origin` et `destination` (identifiants `q:r`), `cargo` (quantités par ressource), `started_at` et `due_at` (secondes Unix).

Au chargement d’une ancienne sauvegarde, chaque avant-poste devient une case de la capitale de son siège. Les identifiants de sites sont traités dans l’ordre alphabétique selon la [table des correspondances](scripts/territory_migration.gd), par exemple Futaies Basses vers le Bois des Lanternes (`1:0`). Si la case est indisponible, la migration choisit la case terrestre libre la plus proche en distance hexagonale. À égalité, elle choisit le plus petit `q`, puis le plus petit `r`. Les cases contrôlées, les royaumes et les rattachements en cours sont préservés. Si aucune case ne convient, le siège reçoit 25 écus et une entrée dans sa chronique.

Le serveur lit l’ancien fichier `territoires.json` lorsque le registre intégré fait défaut, puis enregistre la carte au format 2. En solo, une case de référence déjà rattachée à Pandagart compte comme un avant-poste déjà repris. La sauvegarde solo enregistre la conversion lors de sa prochaine écriture.

La carte reçue dans `ValleySession.territory_map` expose `tiles` (cases contrôlées et bâtiments), `cities` (capitales et bourgs avec leur siège) et `kingdoms` (cités bots), indexés par coordonnées axiales `q:r`. `seats` est indexé par les chaînes `"1"` et `"2"`. Chaque siège a les champs `capital`, `at`, `population_at`, `claims`, `work`, `supplies`, `research` et `surveyed`. Le solo contient le siège `"1"`.

Les clients envoient les ordres hexagonaux avec `send_order("territoire", paramètres)`. Les paramètres sont `["claim", case, ville_source]`, `["build", case, bâtiment]`, `["upgrade", case]`, `["repair", case]`, `["specialty", bourg, spécialité]`, `["supply", bourg]` ou `["research"]`. Le serveur déduit le siège de la connexion authentifiée. Le signal `updated` fournit le résultat dans `order` avec `ok` et `message`. La carte commune est reçue à la connexion, après un ordre et lors de `refresh()`.

Le parcours a été testé avec trois processus séparés sur Windows, dont deux clients utilisant le formulaire du jeu. L’essai sur le Mac mini et les deux iPhone reste à faire. [Serveur Godot sans interface](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_dedicated_servers.html)

## Explorer la ville de démonstration

Lancez `build/Pandagart.exe -- --ville-finie` sur Windows ou ajoutez `?ville=finie` à l’adresse du jeu dans Safari. La partie de test s’ouvre en vue d’ensemble, avec l’académie au niveau 5 et un bâtiment sur chaque parcelle. Les actions de la démonstration se réinitialisent à la prochaine ouverture. Les autres parties gardent leurs propres sauvegardes.

## Essai dans Safari depuis Windows

Installez le modèle d’export Web pour votre version de Godot, puis exportez le préréglage **Web** vers `build/web/index.html`. Dans PowerShell, lancez l’aperçu en indiquant l’adresse Wi‑Fi ou Ethernet du PC.

```powershell
py -3 tools/serve_web_preview.py --bind ADRESSE_IP_DU_PC
```

Ouvrez ensuite `http://ADRESSE_IP_DU_PC:8765/` dans Safari sur l’iPhone connecté au même Wi‑Fi. L’aperçu HTTP sert au test du solo et utilise le pilote audio silencieux. Pour une application web installée avec cache hors ligne, servez l’export standard en HTTPS. Les sauvegardes du navigateur sont liées à l’adresse utilisée. La vallée à deux utilise encore ENet et requiert un client natif. [Guide de l’export Web Godot](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_web.html)

## Essai natif sur iPhone

Le préréglage **iOS** prépare le projet Xcode. Le [guide d’installation sur les deux iPhone](docs/ios.md) détaille la signature, l’autorisation du réseau local et la connexion à la vallée.

## Vérifier

```text
godot --headless --path . --editor --import
godot --headless --path . --script res://tests/world_test.gd
godot --headless --path . --script res://tests/city_progress_test.gd
godot --headless --path . --script res://tests/territory_test.gd
godot --headless --path . --script res://tests/strategy_test.gd
godot --headless --path . --script res://tests/combat_test.gd
godot --headless --path . --script res://tests/game_test.gd
godot --headless --path . --script res://tests/ui_city_test.gd
godot --headless --path . --script res://tests/next_step_test.gd
godot --headless --path . --script res://tests/ui_population_test.gd
godot --headless --path . --script res://tests/ui_map_test.gd
godot --headless --path . --script res://tests/ui_valley_test.gd
godot --headless --path . --script res://tests/ui_heroes_test.gd
godot --headless --path . --script res://tests/ui_research_test.gd
godot --headless --path . --script res://tests/ui_army_test.gd
godot --headless --path . --script res://tests/valley_session_test.gd
godot --headless --path . --script res://tests/army_test.gd
godot --headless --path . --script res://tests/battle_test.gd
godot --headless --path . --script res://tests/tech_test.gd
godot --headless --path . --script res://tests/population_test.gd
godot --headless --path . --script res://tests/research_test.gd
godot --headless --path . --script res://tools/economy_audit.gd
godot --headless --path . --script res://tests/deposit_test.gd
godot --headless --path . --script res://tests/exchange_test.gd
godot --headless --path . --script res://tests/bourg_test.gd
godot --headless --path . --script res://tests/war_test.gd
godot --headless --path . --script res://tests/bot_test.gd
godot --headless --path . --script res://tests/war_map_test.gd
godot --headless --path . --script res://tests/balance_test.gd
godot --headless --path . --script res://tests/goals_test.gd
godot --headless --path . --script res://tests/forge_test.gd
godot --headless --path . --script res://tests/reconnect_test.gd
godot --headless --path . --script res://tests/tutorial_test.gd
godot --headless --path . --script res://tests/audio_test.gd
godot --headless --path . --script res://tests/absence_report_test.gd
godot --headless --path . --script res://tests/playtest_test.gd
```

Les suites `game` et `ui_*` acceptent un dossier de captures après `--` en mode graphique. Lancez chaque suite avec la même résolution et le même dossier de sortie pour réunir les vues portrait.

### Test grandeur nature

Dans Godot local, ajoutez `-- --time-scale=1000` au lancement du jeu solo.
Pour le serveur de test, utilisez `--headless -- --serve --time-scale=1000`.
La variable `PANDAGART_TIME_SCALE` offre le même réglage. Utilisez des sauvegardes
de test, par exemple un dossier distinct via `PANDAGART_VALLEY_DIR` sur le serveur.
La vitesse par défaut est ×1. Les exports release et iOS ignorent ce réglage.

```text
godot --headless --path . --script res://tools/playtest/run_all.gd -- --days=60 --time-scale=1000
```

Le rejeu déterministe produit `journal.json` et `resume.md` dans
`build/playtest/<profil>/`. Le passage complet de 60 jours à ×1000 avec le
seuil de 8 h actualise `docs/playtest/resultats.md`. Les autres passages
complets écrivent leur tableau dans `build/playtest/resultats.md`.
Utilisez `--profile=occasionnel` pour une seule partie ou `--blocked-hours=12`
pour changer le seuil de signalement des périodes sans action utile.

Les deux robots du couple partagent leurs demandes au moment de leurs visites.
La vallée traite ensuite leurs envois comme les autres caravanes. Le profil
24 h/24 agit toutes les cinq minutes simulées. Les profils limitent leurs
rattachements ordinaires à huit parcelles par implantation et continuent de
chercher les gisements manquants et les terrains pour les bourgs.

```text
godot --path . --resolution 390x844 --script res://tests/ui_city_test.gd -- build/captures
```

Le découpage des écrans et le chemin des ordres sont décrits dans la [structure de l’interface](docs/architecture-interface.md).

Les licences des polices sont dans `assets/`. La licence de Godot et celle de ses composants accompagnent l’exécutable dans `build/`.

## Modèle de guerre

`war_march.gd` calcule le trajet le plus rapide sur la grille axiale à partir d’une fonction de coût par case. Les coûts par défaut vont de 1 h en plaine à 3 h en montagne. L’eau bloque le passage. Un guet intact sur la case ou un fortin intact sur la case ou dans une voisine de la même ville quadruple le temps d’entrée.

`war_siege.gd` travaille sur un instantané fourni par l’appelant. La marche s’arrête à la première case ennemie. La bataille suspend sa production et, au-delà de 24 h, réduit de 25 % la production des voisines du même propriétaire. Le modèle expose les pertes d’une évacuation, le retour des habitants à leur cité et le transfert de propriété après une victoire. Une déroute ramène les troupes vivantes, blessés compris, au point de départ. En expédition commune, les deux contingents contournent les cases ennemies jusqu’à leur objectif et partagent le contexte de combat de l’armée de tête. Le bilan conserve leurs effectifs initiaux par provenance. Les marches, les renforts et les retours se sauvegardent en JSON et avancent à la milliseconde.
