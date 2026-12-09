# Pandagart Akademy

Jeu de gestion d’une cité magique. Le solo est enregistré sur l’appareil. La vallée privée héberge deux cités libres sur votre réseau, sur une carte hexagonale commune enregistrée côté serveur.

## Jouer sur Windows

Depuis un clone du dépôt, ouvrez `project.godot` dans Godot 4.7.2 standard, attendez la fin de l’import puis appuyez sur **F5**. Pour produire `build/Pandagart.exe`, installez les modèles d’export de cette version et lancez le préréglage **Windows**. La fenêtre reprend le format iPhone en portrait (390 × 844).

Pour identifier un export Windows, lancez `bash tools/version.sh` depuis Git Bash avant l’export. Le script génère `version_build.json` avec le numéro de build et le commit. Les nouveautés de chaque version sont dans le [journal des nouveautés](CHANGELOG.md).

Pour remplacer la musique du jeu à titre privé, déposez `theme.ogg` dans `assets/audio/musique-privee/`, un dossier ignoré par Git. [Import et déploiement iOS](docs/audio.md#thème-privé)

### Première partie

1. Sur l’écran de titre, choisissez **Entrer à l’Académie**.
2. La cité s’ouvre directement, sans carte ni bouton flottant. Pour changer son nom, ouvrez la fiche de la capitale dans **Territoires**.
3. Personne ne vous prend par la main. Le Camp de bûcherons se construit en 20 secondes, la Serre lunaire en 30 et la première amélioration (Camp de bûcherons II) en 45. L’Académie atteint le niveau II en quatre à cinq minutes : Maëlys rejoint alors l’Académie gratuitement avec 50 gardes, une seule fois par partie (par joueur en vallée). Une minute plus tard, une bande de pillards campe sur une case voisine : la carte la marque, et sa case propose **Chasser les pillards** (aussi dans l’onglet **Pillards** des expéditions, sans frais). L’escarmouche dure environ une minute ; la case libérée peut ensuite être rattachée. Ignorés, les pillards restent sur leur case sans rien détruire. Un contour discret marque l’action conseillée dans la fiche ouverte, et la **Chronique** affiche le prochain objectif pour qui veut le lire. Les boutons **?** ouvrent l’aide contextuelle. Le **Grimoire** rassemble les règles, les héros, les unités et les ressources ; ses **Réglages du guide** relancent ce parcours ou le passent (**Jouer sans le guide**).

   La durée d’un combat suit la taille des armées : environ une minute pour une escarmouche de cinquante soldats, une demi-heure vers 1 000 contre 1 000, quelques heures pour des dizaines de milliers, jamais des jours. Le vainqueur et les pertes ne dépendent que des règles du combat, pas de son rythme. [Premières minutes et rythme des combats](docs/equilibrage.md#premières-minutes)

   **Armées de masse.** Un soldat est un habitant qui s’engage : recruter 500 gardes retire 500 habitants de la capitale, qui garde toujours 2 000 habitants. On recrute par lots (50 et 100 à l’Académie I, puis 500, 1 000, 2 000 et 5 000) ; la fiche indique combien d’habitants il restera et combien de postes se videront. Un soldat mange deux repas par heure, où qu’il soit ; la disette fait déserter l’armée dans la même proportion que les habitants partent. **Rendre à la vie civile** renvoie des soldats chez eux, dans la limite des logements libres, sans rembourser leur formation. [Armées de masse](docs/equilibrage.md#armées-de-masse-p2)

   Aux Lanternes, une victoire rapporte du butin si un crédit a été réservé au départ. Elle compte pour le Conseil même sans butin. Au retour, les blessés entrent selon les places libres. Les autres attendent en convalescence.

La plupart des héros se forment à l’Académie quand elle atteint le niveau requis. Izel, Bastien, Ysée et Constance ne se forment pas : chacun rejoint l’Académie une seule fois par partie (par joueur en vallée), sur un exploit dont la galerie donne l’indice et la progression. Une **fièvre** peut frapper un de vos bourgs après le niveau III : envoyez 60 herbes depuis la fiche du bourg avant la fin du délai. [Héros d’événement](docs/equilibrage.md#héros-dévénement)

Certains héros se méritent par une **quête** de l’Académie, en plusieurs étapes, qui se termine par un choix. La première, « Le cachot oublié », commence au niveau III : trois élèves manquent à l’appel. Ouvrez l’enquête, puis fouillez la loge depuis la fiche de l’Académie ; un écran de récit raconte chaque étape et la Chronique liste les quêtes en cours. À la fin, dénoncez Agathe (elle quitte l’Académie pour de bon) ou engagez-la (elle rejoint votre troupe). [Quêtes](docs/equilibrage.md#quêtes)

Faites glisser la Cité pour explorer la carte 3D et zoomez avec deux doigts ou la molette. **Recentrer** ramène au cadrage initial. Touchez un bâtiment pour voir son rôle et son amélioration. Les niveaux de l’académie étendent la ville sur la campagne qui l’entoure et ouvrent de nouvelles parcelles. Chaque parcelle est dédiée à un seul bâtiment : sa fiche montre ce bâtiment, son coût et sa durée, puis **Construire** ([plan des parcelles](scripts/world.gd), `LOT_PLAN`). Pendant un chantier ou une amélioration, le temps restant s’affiche au-dessus de l’échafaudage. Les compteurs de ressources ouvrent le détail des réserves et de leur production.

En solo, les productions, les chantiers, les formations, les voyages et les batailles rattrapent le temps écoulé au retour. Après plus de 15 minutes réelles, **Pendant votre absence** s’ouvre automatiquement. Retrouvez ensuite ce bilan dans la **Chronique**. Il n’y a plus de journal des événements : après une absence courte, ce qui s’est passé se découvre dans la cité, sur la carte et dans les fiches.

### Vocabulaire

- Un **bourg** est une petite ville fondée en construisant une **Maison du prévôt** sur un terrain rattaché. Il a sa population, ses réserves de vivres et une spécialité.
- Un **gisement** est la ressource d’un terrain. Dans **Territoires**, rattachez la case puis affectez un habitant pour l’exploiter.
- L’**influence** est le nombre de cases que vos habitants peuvent tenir : une case pour deux habitants (capitale et bourgs), plus deux par niveau de l’Académie. Le cœur de chaque ville est gratuit. **Territoires** affiche « Influence 14 / 18 ». Au-delà, les cases les plus lointaines deviennent **instables** : elles produisent moitié moins, leur contour est hachuré et leur fiche indique les habitants manquants. Une case instable depuis 24 h redevient neutre ; Territoires compte les cases instables et la fiche de la case indique le délai avant la perte. Si la population remonte avant, la case redevient stable.
- Une **essence** est une ressource magique rare dont certaines recherches et recettes de forge ont besoin.
- Une **route commerciale** relie votre capitale à un **marché** (Marché des Halles, marché bâti sur une case ou cité du jeu). Ses caravanes font l’aller-retour en boucle et rapportent des écus à chaque voyage ; plus le marché est loin, plus elle rapporte, et plus elle est exposée aux pillards et aux ennemis en guerre. Elle se trace depuis la fiche d’un marché (« Nouvelle route ») en touchant un marché cerclé d’or sur la carte ; ses caravanes y avancent ensuite, escortées ou non. Une **caravane** de la vallée transporte aussi des ressources envoyées à l’autre cité ; vers un bourg, elle transporte des vivres.
- La **vallée** est la carte hexagonale de **Territoires**. En solo, elle réunit votre cité et les cités du jeu. En vallée à deux, le serveur partage la carte et les échanges entre deux cités libres : aucune alliance n’est imposée.

## Héberger deux cités sur le Mac mini

Copiez le projet Godot sur le Mac mini et ouvrez un terminal dans son dossier. Choisissez deux codes distincts d’au moins six caractères et attribuez-en un à chaque cité. Avec Godot installé dans Applications, lancez le serveur avec les deux variables ci-dessous.

```bash
export PANDAGART_CITE_1='remplacer-par-votre-premier-code'
export PANDAGART_CITE_2='remplacer-par-votre-second-code'
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . -- --serve
```

Quand le terminal indique « vallée prête », laissez-le ouvert. Un seul monde : il n’y a ni partie solo ni choix de mode sur les iPhone. Chaque iPhone est relié une fois pour toutes à sa cité par le déploiement du Mac mini, qui dépose dans l’app un fichier de liaison (adresse, siège, code) ; on ouvre le jeu et on est dans sa cité. Sans liaison, l’écran titre affiche « Cet iPhone n’est relié à aucune cité ». [Relier chaque iPhone à sa cité](docs/ios.md#4-un-seul-monde--relier-chaque-iphone-à-sa-cité) Sur PC, le jeu ouvre la partie de démonstration locale, ou une cité de la vallée avec `-- --siege=1` (ou 2). Le serveur écoute sur le port UDP 24422. Les sauvegardes du serveur se trouvent dans le sous-dossier `vallee` des données utilisateur Godot du Mac mini.

Pour lancer la vallée automatiquement à l’ouverture de session et consulter ses journaux, suivez le [guide du serveur sur le Mac mini](docs/serveur-mac.md).

Pour remettre une seule cité à neuf, ouvrez le dépôt du serveur dans Terminal sur le Mac mini et lancez la commande avec le numéro de siège voulu. Dans la vallée actuelle, `1` correspond à Eresh et `2` à Guira.

```bash
bash tools/macos/remettre-cite-a-neuf.sh 1
```

Saisissez `oui` pour confirmer, ou ajoutez `--oui` à la commande. Le serveur s’arrête le temps de copier la vallée dans `~/Jeux/sauvegardes-vallee/avant-remise-cite-<n>-<date>…` et de remettre la cité à son état de départ. Ses activités communes en cours sont annulées et les caravanes de l’autre cité font demi-tour. Le script redémarre la vallée et attend sa confirmation dans le journal. Le guide repart à la prochaine connexion de l’iPhone avec l’app à jour.

Le déploiement Mac examine les fichiers ajoutés par la version distante avant de mettre le dépôt à jour. Il retire uniquement les métadonnées Godot locales non suivies qui occupent exactement ces chemins (`.import` et `.uid`). Les versions suivies arrivent ensuite avec la mise à jour en avance rapide.

Les deux joueurs parcourent la même carte hexagonale dans **Territoires**. Les terres de la Cité 1 sont dorées, celles de la Cité 2 sont vert jade et les cités du jeu sont mauves. À la création de la vallée, les capitales portent les noms réglés sur le Mac (`CAPITALE_1`, `CAPITALE_2`), Pandagart et Lunargent par défaut. [Noms des capitales](docs/serveur-mac.md#noms-des-capitales-à-la-création-de-la-vallée) Chaque joueur peut consulter les terres de l’autre cité et gérer ses propres cases et bourgs depuis leurs fiches. La fiche de la vallée (**⚙ Réglages → Vallée → Voir l’autre cité et les caravanes**) affiche les marches ennemies et les sièges chez l’autre cité, avec un accès à la campagne. **Voir l’activité de la vallée** donne accès aux recherches, fondations de bourgs et livraisons récentes de l’autre cité. Ouvrez **Envoyer une caravane** depuis cette fiche ou depuis un bourg de l’autre cité pour livrer jusqu’à 100 unités à la capitale ou des vivres à un bourg. **Caravanes en route** indique les trajets envoyés et entrants.

Le **Projet de la semaine** est facultatif. Chaque cité peut contribuer à son heure en livrant au moins 20 vivres à un bourg de l’autre cité ou en menant une expédition commune à la victoire. La semaine commence le lundi à 0 h UTC selon l’horloge du serveur. Deux contributions valent une mention dans chacune des chroniques.

L’app rejoint sa cité au lancement et au retour au premier plan. Tant que le serveur ne répond pas (loin du Wi-Fi de la maison, Mac éteint), l’écran d’attente « La vallée est hors de portée » retente seul (1, 2, 5 puis 10 secondes au plus) et la partie reprend dès que le serveur répond ; il n’y a aucune partie hors ligne. En pleine partie, l’indicateur affiche **En ligne**, **Reconnexion…** ou **Hors ligne** avec l’heure du dernier état reçu, et l’écran d’attente revient après six secondes sans serveur. Un refus de code, de siège ou de version affiche le motif et l’app réessaie toutes les 30 secondes. [Hors de portée et reconnexion](docs/ios.md#5-hors-de-portée-et-reconnexion)

Clairval et le Val-du-Cerf rejoignent le Cercle de l’Aube, entre lumière et bois enchantés. Cendrecime et Brumelac relèvent du Pacte des Cendres, entre cendres et brumes. Haut-Regain et Silexbourg représentent les royaumes humains, entre terres agricoles et ateliers. Chaque cité garde sa spécialité tant que les gisements exploités dégagent un surplus. Son marché accueille les routes commerciales des joueurs, et elle trace elle-même deux routes. Elle rattache au plus une case libre par jour, jusqu’à 18 en plus de sa capitale et dans la limite de son influence (même règle que les joueurs, avec 12 habitants au départ et un de plus par jour), en privilégiant les essences à huit cases ou moins. Les cités qui visent la même case le même jour sont départagées par coordonnées axiales croissantes. Un différend sur une essence laisse un grief. La production et les fortifications du siège réduisent la menace. Les mêmes règles s’appliquent en solo et en vallée, y compris au retour d’une absence.

La conquête de la capitale d’une cité ferme son marché : les routes qui y mènent ferment et leurs escortes rentrent. Les règles des routes et leurs réglages sont dans [Équilibrage](docs/equilibrage.md#commerce).

Le serveur écrit `carte-vallee.json` au format `SAVE_VERSION = 7` et lit aussi les versions 1 à 6 : la version 6 compte les habitants en personnes, la version 7 les troupes en soldats (chaque ancienne unité devient dix soldats au chargement). Une écriture atomique enregistre la carte (`map`), les deux cités (`worlds`), les caravanes (`exchange`) et les reçus d’ordres (`requests`). Les clients et le serveur utilisent `PROTOCOL = 14` (la carte garde la garnison de chaque cité du jeu). Les deux constantes de la vallée sont définies dans [valley_session.gd](scripts/valley_session.gd). La sauvegarde solo utilise `SAVE_VERSION = 3`, défini dans [world_store.gd](scripts/world_store.gd).

La carte porte sa géographie dans la clé `geography`, en solo comme dans `map` et dans l’instantané envoyé aux clients. Sans cette clé, la carte garde la géographie historique pendant toute sa vie (Lunargent en `2:2`). Les parties créées entre le lot 5 de la carte v2 et la vallée v3 gardent la vallée v2 (`vallee-2`) : le relief historique, Lunargent en `-8:-3`, à 11 cases de Pandagart, six cités du jeu à 22–35 cases des deux capitales, et pour chacune des huit capitales un repaire à 3 pas, un ambre à 5 pas, un givre à 7 pas et une foudre à 6 pas. Une nouvelle partie solo et une nouvelle vallée à deux reçoivent la vallée v3 (`vallee-3`) : mêmes capitales, mêmes distances et mêmes rôles de sites, sur une île environ 50 % plus grande faite de régions naturelles (forêts, chaînes de montagnes et collines en bandes, plaines, landes, lacs et rivières continues). Son terrain et sa qualité sont figés dans [territory_v3_relief.gd](scripts/territory_v3_relief.gd), écrit par `tools/geography/valley_v3_bake.gd` à partir du générateur `tools/geography/valley_v3_generator.gd` ; `tests/territory_test.gd` vérifie que les deux concordent. Les cases valides vont jusqu’au rayon 52 ; au-delà du rayon 42, l’historique et la v2 ne portent que de l’eau. Une carte ou un instantané d’une géographie inconnue est refusé. Les profils sont définis dans [territory_map.gd](scripts/territory_map.gd).

L’ordre réseau `send_order("caravane", [destination, cargo, request_id])` débite la capitale du siège authentifié dès le départ. `destination` est l’identifiant hexagonal `q:r` de la capitale ou d’un bourg de l’autre cité. `cargo` associe des clés de `world.resources` à des quantités de type `int` strictement positives, avec un plafond de 100 unités au total. Un bourg accepte uniquement `vivres`. Le trajet dure 68 secondes plus 9 secondes par case de distance hexagonale entre la capitale de départ et la destination. Le serveur vérifie la place disponible à l’arrivée et renvoie le surplus. Il livre aussi quand le destinataire est hors ligne et inscrit le détail dans les deux chroniques.

### Ordres de guerre

En vallée, utilisez `send_order("guerre", paramètres)`. En solo, les mêmes paramètres passent par `Actions.perform(world, "guerre", paramètres)`. Les cases utilisent les coordonnées `q:r`. `unités` associe les identifiants de troupes formées à leurs effectifs entiers. Une armée de départ engage le héros sélectionné et les effectifs demandés. Les renforts engagent uniquement les troupes.

| Paramètres | Action et champs de réponse supplémentaires |
| --- | --- |
| `["envoyer", cible, unités]` | Départ de la capitale vers un repaire, ou vers une case d’une nation (cité du jeu ou autre siège) contre laquelle la guerre est effective (préavis de 12 h écoulé). `arrival_at` indique l’arrivée prévue. |
| `["inviter", cible, unités]` | Réserve la première armée pour une expédition commune en vallée. L’invitation expire à `expires_at` et rend les réserves si elle expire. |
| `["rejoindre", war_id, unités]` | L’autre cité engage sa propre armée. Chacune part de sa capitale. `arrival_at` est l’arrivée de la dernière armée. L’armée de tête fournit le contexte de combat commun. |
| `["renfort", war_id, unités]` | Déploie des troupes pendant une marche ou un siège actif : en défense, pour sa propre case ou celle d’une nation de son camp ; en attaque, aux côtés d’une nation de son camp, si l’on est soi-même en guerre effective contre le défenseur. L’arrivée est prévue à `arrival_at`. L’armée venue en renfort rejoint la bataille depuis une case limitrophe accessible. |
| `["declarer", nation]` | Déclare la guerre à une nation : un siège (`"1"`, `"2"`) ou une cité du jeu (sa capitale `q:r`). Si elle est déjà en guerre, on rejoint le camp opposé au sien. `effective_at` indique la fin du préavis, `joined` l’entrée dans une guerre existante. |
| `["paix", nation]` | Propose la paix à une nation du camp adverse. Si elle accepte, le siège quitte la guerre ; une cité du jeu répond aussitôt quand sa règle de paix le permet. |
| `["accepter", nation]` | Accepte la paix proposée par cette nation : elle quitte la guerre. |
| `["refuser", nation]` | Refuse la paix proposée par cette nation. |
| `["evacuer", war_id]` | Le défenseur évacue une seule fois la case assiégée. `evacuation` contient `tile`, `buildings_lost` et `residents_saved` par cité. Les travailleurs retrouvent une place libre dans la population et les résidents de la case rejoignent leur cité. |

Une réponse contient `ok` et `message`. En cas de succès, un ordre de campagne contient aussi `war_id` et un ordre diplomatique `diplomacy_war`. En vallée, elle est fournie dans `updated.order`. `snapshot.wars` est un dictionnaire indexé par `war_id` avec les campagnes auxquelles le siège participe, les invitations qui lui sont destinées et les campagnes bots qui visent l’un des deux sièges. En solo, la même vue est accessible dans `Territory.state(world)["wars"]`. Chaque campagne expose `status`, `target`, `lead`, `defender`, `invited`, `marches`, `reinforcements`, `returns`, `battle`, `attacked_tiles`, `zone`, `result`, `evacuation` et `finished_at`. Chaque trajet indique sa provenance, son héros éventuel, son chemin, sa position et `arrival_at`. Les dates sont exprimées en secondes Unix. Le bilan `battle.forces` répartit les effectifs et les pertes par provenance.

Une nation du camp du défenseur peut envoyer un renfort préventif pendant la marche ennemie, même si le site est sans garnison. Les renforts présents à l’ouverture défendent le site. Le jeu vous avertit si le renfort arrivera après l’assaut.

Une victoire contre un repaire rapporte du butin si la capitale a réservé 1 crédit au départ. Chaque capitale peut stocker jusqu’à 8 crédits et en récupère 1 toutes les 3 h. Sans crédit, la victoire compte quand même, sans butin. Reprendre une case à un bot ne coûte aucun crédit. Sur l’Atlas, les victoires contre les repaires et les victoires communes comptent pour les objectifs du jour et les quêtes du Conseil. Une victoire commune compte pour les deux cités.

Les blessés de retour entrent en capitale ou au bourg selon les places libres. Les autres attendent en convalescence. Chaque heure, la ville en accueille selon ses places et ses vivres. Elle dépense un repas par blessé admis de cette façon : les blessés rentrés redeviennent des habitants. Les survivants redeviennent disponibles à leur retour.

Les armées traversent leurs terres, les cases libres, les terres des nations de leur camp et celles de l’autre siège tant qu’il n’est pas en guerre contre elles ; elles contournent les cases ennemies intermédiaires. Le défenseur déploie les troupes disponibles de son siège pour la cité qui possède la case. La cité de tête reçoit la case conquise. Une capitale ou un bourg ne change jamais de mains : la victoire sur une capitale fait capituler sa nation (voir ci-dessous). L’invitation commune reste ouverte 24 heures. Les durées et les effectifs se règlent dans `war_map.gd`, `war_march.gd`, `war_siege.gd`, `diplomacy.gd` et `bot_cities.gd`.

### Guerre entre nations

Règles de Kévin du 2026-12-07, dans `scripts/diplomacy.gd`. La **guerre** est un état diplomatique entre nations : les deux sièges et les six cités du jeu. Une **bataille** est un combat précis à l’intérieur d’une guerre. Par défaut, tout le monde est en paix ; les alliances naissent des camps.

- **Déclaration libre, préavis de 12 h.** Dans **Diplomatie**, touchez une nation, puis **Déclarer la guerre**. La nation visée est prévenue tout de suite. Les attaques deviennent possibles après le préavis, annoncé par une notification de l’iPhone. Les repaires s’attaquent toujours.
- **Deux camps.** Chaque guerre a un camp A et un camp B, chacun mené par son premier membre. Déclarer la guerre à une nation déjà en guerre, c’est rejoindre le camp opposé au sien (sa plus ancienne guerre) et devenir l’ennemi de tout ce camp, avec son propre préavis. Une nation n’est jamais dans les deux camps d’une même guerre et ne déclare pas la guerre à un allié de camp ; pour combattre les deux camps, elle mène une autre guerre.
- **Batailles à deux côtés et renforts.** Une bataille oppose toujours deux côtés. Les nations du même camp y entrent comme renforts (`["renfort", war_id, unités]`).
- **Commerce.** Une route entre deux nations de camps opposés est suspendue pendant la guerre effective et reprend à la paix ; aucune route ne s’ouvre vers le marché d’une nation en guerre contre soi. Les patrouilles d’un ennemi interceptent les caravanes qui traversent ses terres ou passent près de ses armées.
- **Paix séparée.** Une nation propose la paix à une nation du camp adverse ; si celle-ci accepte, la première quitte la guerre et les autres membres continuent. La guerre se termine quand un camp est vide.
- **Capitulation et tribut.** Quand la capitale du chef d’un camp tombe, la guerre se termine. Chaque nation du camp vaincu verse aux vainqueurs 20 % de ses rentrées d’écus pendant 5 jours. Le montant est fixé à la capitulation d’après la production d’écus et les routes commerciales. Chaque versement est limité aux écus disponibles. Si la capitale d’un autre membre tombe, il quitte seul la guerre et verse le même tribut. Tout le monde garde sa cité. L’onglet affiche les écus et les jours restants.
- **Cités du jeu.** Chaque jour, elles choisissent selon leurs réserves, leur sécurité, leur personnalité et leurs souvenirs. L’Aube et les Cendres privilégient le commerce. Haut-Regain et Silexbourg peuvent déclarer la guerre et lancer un raid frontalier après le préavis de 12 h, à partir de votre Académie III. Leur rang et leur population suivent les joueurs. Dans **Diplomatie**, ouvrez une cité pour voir son humeur envers vous et lire ses lettres, conservées sur sa fiche. Le solo et le serveur font les choix localement, sans Internet. Les parties en cours gardent leur carte et reçoivent les nouvelles personnalités.
- **Rythme.** Toutes les batailles de la carte suivent le rythme selon la taille des armées (`battle_engine.gd`, `turn_seconds_for`) : 36 tours au plus, guerre de zone après 12 tours. Le « rythme de siège » à part des raids (24 fois plus lent, jusqu’à 72 h) n’existe plus.
- **Usure des armées.** Après 6 h de suite hors de vos terres et de celles de votre camp, des soldats rentrent chaque heure à leur cité. Plus l’armée est loin des terres amies, plus ils sont nombreux à rentrer. Ils redeviennent habitants s’il reste de la place, sinon ils partent. Un héros rentre si son armée n’a plus de soldats. Les escortes, les cités du jeu et les troupes qui bloquent une case neutre suivent la même règle. Un poste de blocus sur vos terres est à l’abri.
- **Onglet Diplomatie.** Retrouvez vos relations et les guerres de la vallée entre **Territoires** et **Expéditions**. Touchez une nation pour voir ses actions. Le bilan d’absence et les notifications de guerre ou de blocus ouvrent la ligne concernée. Depuis un blocus, touchez le nom de la case pour la voir sur la carte. Maintenez le doigt sur l’onglet pour lire son aide.
- **Subsides.** Depuis la ligne de l’autre joueur, donnez-lui des écus. Ils arrivent aussitôt à sa capitale si son entrepôt a la place. Cette aide directe complète les caravanes. Une cité du jeu peut accepter des écus pour vous laisser quitter une guerre ou pour rejoindre votre camp avec 12 h de préavis. Le prix ou la raison du refus s’affiche avant le paiement.
- **Données et réseau.** La vallée sauvegarde les guerres, les camps, les propositions de paix, les tributs, les blocus et l’usure avec la carte. Mettez à jour le serveur et les deux iPhone ensemble (protocole 19). Les parties en cours conservent leurs cités, écus, troupes, guerres et campagnes ; leurs armées commencent leurs 6 h de grâce au premier chargement.

#### Le blocus

En guerre, ouvrez la fiche d’une case sous votre influence pour **Construire un poste de blocus**, puis choisissez sa garnison. Le poste coûte du bois, de la pierre et des écus. Tant que vous payez son entretien quotidien et que des soldats le gardent, il fonctionne même pendant votre absence. Vous pouvez aussi faire stationner une armée sur une case neutre, puis toucher **Bloquer**. Pour libérer la case, démontez le poste ou rappelez l’armée.

Le symbole rouge signale les cases bloquées à tout le monde. Votre camp et les neutres passent librement. Une armée adverse qui arrive engage une bataille. Une caravane adverse fait demi-tour si elle n’a pas d’escorte. Son escorte peut se battre et ouvrir le passage. Une victoire de l’assaillant détruit le poste ou chasse les troupes. Les routes vers les autres cités cherchent un détour pour leur prochain voyage.
- **Migration.** Une carte enregistrée avant la guerre : les campagnes en cours entre deux nations reçoivent une guerre déjà effective, et un siège au rythme de siège passe au rythme normal avec ses frappes et ses pertes (temps écoulé converti, échéances recalculées). Aucune troupe n’est perdue.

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

## Retours de test

Dans la **Chronique**, à côté de **Son**, ou depuis l’aide **?** de l’écran en cours, touchez **Envoyer un retour**. La fiche affiche une vignette de l’écran de jeu, un champ de texte multiligne pour la dictée iOS et une catégorie facultative. Chaque retour contient une capture PNG et un fichier JSON lisible avec le texte, le contexte et un résumé de la partie.

Sur le Mac mini, les paires `<date>-cite<n>-<id>.json` et `.png` arrivent dans `~/Library/Application Support/Godot/app_userdata/Pandagart Akademy/vallee/retours/`. Si le serveur utilise un dossier personnalisé, elles arrivent dans son sous-dossier `retours/`. Le numéro de cité dans le nom du fichier correspond au siège connecté lors de l’envoi.

L’app conserve jusqu’à 50 retours dans `user://retours/en_attente/` et les transmet du plus ancien au plus récent à la prochaine connexion. Elle les retire de la file après confirmation par le serveur. Quand la file est pleine, le formulaire garde la saisie et indique comment libérer de la place. En solo, une copie lisible reste aussi dans `user://retours/`.

Le retour indique la version du projet ou le commit si le build renseigne `application/config/git_commit` ou la variable `PANDAGART_BUILD_COMMIT`.

## Vérifier

Depuis le dossier du projet, lancez d’abord l’import, puis les suites dans l’ordre de `mayhem.toml`. Remplacez `godot` par le chemin vers l’exécutable local si nécessaire.

```text
godot --headless --path . --import
godot --headless --path . --script res://tests/world_test.gd
godot --headless --path . --script res://tests/city_progress_test.gd
godot --headless --path . --script res://tests/territory_test.gd
godot --headless --path . --script res://tests/strategy_test.gd
godot --headless --path . --script res://tests/combat_test.gd
godot --headless --path . --script res://tests/game_test.gd
godot --headless --path . --script res://tests/valley_session_test.gd
godot --headless --path . --script res://tests/battle_test.gd
godot --headless --path . --script res://tests/tech_test.gd
godot --headless --path . --script res://tests/population_test.gd
godot --headless --path . --script res://tests/research_test.gd
godot --headless --path . --script res://tests/forge_test.gd
godot --headless --path . --script res://tests/reconnect_test.gd
godot --headless --path . --script res://tests/army_test.gd
godot --headless --path . --script res://tests/deposit_test.gd
godot --headless --path . --script res://tests/exchange_test.gd
godot --headless --path . --script res://tests/bourg_test.gd
godot --headless --path . --script res://tests/war_test.gd
godot --headless --path . --script res://tests/bot_test.gd
godot --headless --path . --script res://tests/war_map_test.gd
godot --headless --path . --script res://tests/balance_test.gd
godot --headless --path . --script res://tests/goals_test.gd
godot --headless --path . --script res://tests/tutorial_test.gd
godot --headless --path . --script res://tests/next_step_test.gd
godot --headless --path . --script res://tests/ui_army_test.gd
godot --headless --path . --script res://tests/ui_city_test.gd
godot --headless --path . --script res://tests/ui_fiche_test.gd
godot --headless --path . --script res://tests/ui_heroes_test.gd
godot --headless --path . --script res://tests/ui_map_test.gd
godot --headless --path . --script res://tests/ui_population_test.gd
godot --headless --path . --script res://tests/ui_research_test.gd
godot --headless --path . --script res://tests/ui_valley_test.gd
godot --headless --path . --script res://tests/audio_test.gd
godot --headless --path . --script res://tests/absence_report_test.gd
godot --headless --path . --script res://tests/playtest_test.gd
godot --headless --path . --script res://tests/feedback_test.gd
godot --headless --path . --script res://tests/version_test.gd
```

Les suites `game` et `ui_*` acceptent un dossier de captures après `--` en mode graphique. La suite `ui_city` capture notamment la Cité après une absence courte, au retour après 20 minutes et après fermeture du bilan.

Les tests, le playtest et les outils de capture coupent le bus Master au démarrage. Vous pouvez aussi lancer Godot avec `--audio-driver Dummy` pour désactiver la sortie audio, même en mode graphique.

```text
godot --path . --audio-driver Dummy --resolution 390x844 --script res://tests/ui_city_test.gd -- res://build/captures
```

## Test grandeur nature

Dans Godot local, ajoutez `-- --time-scale=1000` au lancement du solo ou utilisez `--headless -- --serve --time-scale=1000` pour le serveur. La variable `PANDAGART_TIME_SCALE` offre le même réglage. Utilisez des sauvegardes de test. Sur le serveur, `PANDAGART_VALLEY_DIR` permet de choisir un dossier dédié. La vitesse par défaut est ×1 et les exports release et iOS ignorent ce réglage.

```text
godot --headless --path . --script res://tools/playtest/run_all.gd -- --days=60 --time-scale=1000
```

Le rejeu déterministe produit `journal.json` et `resume.md` dans
`build/playtest/<profil>/`. Le passage complet de 60 jours à ×1000 avec le
seuil de 8 h actualise `docs/playtest/resultats.md`. Les autres passages
complets écrivent leur tableau dans `build/playtest/resultats.md`.
Utilisez `--profile=occasionnel` pour une seule partie ou `--blocked-hours=12`
pour changer le seuil de signalement des périodes sans action utile.

```text
godot --headless --audio-driver Dummy --path . --script res://tools/playtest/carte_v2.gd
```

Ce protocole joue les trois géographies sur 45 jours :
partie à deux, absence d’un siège de J7 à J30 avec relecture du serveur, solo.
Il écrit `docs/playtest/carte-v2.md` (historique → vallée v2) et
`docs/playtest/geographie-v3.md` (vallée v2 → vallée v3), relevés J1, J7, J14,
J30, J45 par siège et par matière. `-- --only=vallee-3:miroir` joue une seule
partie, `-- --report` relit les journaux de `build/playtest/carte-v2/` et
`-- --pair=vallee-2:vallee-3` n’écrit que le rapport de cette paire.

```text
godot --headless --audio-driver Dummy --path . --script res://tools/geography/valley_v3_bake.gd
```

Cet outil refige la vallée v3 après un changement du générateur et propose les
sites des royaumes sur le nouveau terrain (`-- --check` vérifie seulement que la
carte figée est à jour).

Les deux robots du couple partagent leurs demandes au moment de leurs visites.
La vallée traite ensuite leurs envois comme les autres caravanes. Le profil
24 h/24 agit toutes les cinq minutes simulées. Les profils limitent leurs
rattachements ordinaires à huit parcelles par implantation et continuent de
chercher les gisements manquants et les terrains pour les bourgs.

## Documentation

- Progression et mesures · [Feuille de route](docs/roadmap/2026-11-30-pandagart.md), [Équilibrage](docs/equilibrage.md), [Audit du joueur parfait](docs/audit-joueur-parfait.md), [Résultats du test grandeur nature](docs/playtest/resultats.md)
- Interface et rendu · [Structure de l’interface](docs/architecture-interface.md), [Direction artistique](docs/direction-artistique.md), [Performance](docs/performance.md), [Audio](docs/audio.md)
- Déploiement · [Serveur sur le Mac mini](docs/serveur-mac.md), [Installation et essais iOS](docs/ios.md)

Les licences des polices sont dans `assets/`. La licence de Godot et celle de ses composants accompagnent l’exécutable dans `build/`.

## Modèle de guerre

`war_march.gd` calcule le trajet le plus rapide sur la grille axiale à partir d’une fonction de coût par case. Les coûts par défaut vont de 1 h en plaine à 3 h en montagne. L’eau bloque le passage. Un guet intact sur la case ou un fortin intact sur la case ou dans une voisine de la même ville quadruple le temps d’entrée.

`war_siege.gd` travaille sur un instantané fourni par l’appelant. La marche s’arrête à la première case ennemie. La bataille suspend sa production et, après 12 tours de bataille, réduit de 25 % la production des voisines du même propriétaire. Le modèle expose les pertes d’une évacuation, le retour des habitants à leur cité et le transfert de propriété après une victoire. Une déroute ramène les troupes vivantes, blessés compris, au point de départ. En expédition commune, les deux contingents contournent les cases ennemies jusqu’à leur objectif et partagent le contexte de combat de l’armée de tête. Le bilan conserve leurs effectifs initiaux par provenance. Les marches, les renforts et les retours se sauvegardent en JSON et avancent à la milliseconde.
