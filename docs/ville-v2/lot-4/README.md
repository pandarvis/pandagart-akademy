# Ville v2 · Lot 4 — Gestes iPhone, plan et raccourcis de quartier

Référence : lot 4 de `ville/TICKETS.md` et la section « Visiter la cité » de `ville/PROPOSITION.md`. La caméra et les gestes du prototype (`ville/prototype.gd`) sont repris dans le jeu. Le jeu ne dépend pas de `res://ville/`. Aucune règle de jeu ne change.

> **Mise à jour du 2026-12-06 (écran Cité épuré).** Le bandeau de la cité (Académie, lieu cadré, Plan, appareil photo) et les raccourcis de quartier sont retirés. La vue d’ensemble s’atteint au pincement, un double toucher sur un endroit vide ramène au parvis et le mode photo s’ouvre depuis ⚙ → Affichage. Captures : [docs/captures/cite-epuree](../../captures/cite-epuree/).

## Ce que voit le joueur

- **Bandeau de la cité**, sous les compteurs : **Académie** à gauche, le nom du lieu cadré au centre (« Parvis des Veilleurs », « Les Forges »…, « Plan de la cité »), **Plan** à droite. Les deux boutons mesurent 44 points et restent dans les marges sûres.
- **Académie** range la fiche ouverte et ramène la caméra au parvis par un trajet doux (0,42 s).
- **Plan** recule jusqu’à la vue d’ensemble permise par le rang de l’Académie (58 unités de large au rang V, centrée sur 0 / 1,8). Une étiquette par quartier ouvert se pose sur le plan : Place du marché (II), Les Forges (III), Les Cultures (IV), Hauts-du-Val (V). Toucher une étiquette rejoint le quartier. Toucher de nouveau **Plan** rend le cadrage d’avant.
- **Cadrage de départ** : le perron, la place et les quatre emprises de la fondation, au centre de la partie dégagée de l’écran, à tout rang.
- **Aller-retour** vers un autre écran : un cadrage manuel est retrouvé tel quel ; le parvis, le plan ou un quartier sont recadrés dans la zone visible du moment.

## Gestes

| Geste | Comportement |
|---|---|
| Glisser d’un doigt | Le sol reste accroché sous le doigt. Le seuil du tap (7 unités du canvas) franchi, tout le trajet depuis le contact est rattrapé. |
| Pincer | Le zoom change autour du point entre les deux doigts. Le sol sous ce point suit les doigts, même s’ils se déplacent ensemble. |
| Second doigt pendant un glissement | Le geste devient un pincement, sans saut. Au lever d’un doigt, celui qui reste reprend le glissement depuis sa position. |
| Tap | Un toucher qui a bougé de plus de 7 unités n’est plus un tap. |
| Lâcher | Inertie amortie (vitesse mesurée pendant le glissement, plafonnée à 2,8 largeurs d’écran par seconde, coupée si le doigt s’est arrêté plus de 100 ms ou après un pincement). |
| Limites | Pendant le contact, le dépassement est freiné et reste sous 2 unités. Au lâcher, la caméra revient doucement dans ses limites. En vue générale, les limites se resserrent autour du centre du plan. |
| Zoom | Continu de la vue rapprochée (`MIN_ZOOM`) à la vue d’ensemble du rang. En reculant, la vue se redresse. |
| Fin de geste | Un doigt posé sur la cité garde son geste au-dessus du HUD (bandeau, feuillet, onglets) jusqu’à son lâcher. Un second doigt posé sur le bandeau rejoint le pincement. |
| Bords système | Aucun geste ne commence dans la marge du haut (barre d’état) ni dans celle de la barre d’accueil. `display/window/ios/suppress_ui_gesture=false` : le geste d’iOS au bord inférieur passe du premier coup. |
| Double toucher | Retour au parvis (comme Académie). |

**Réduire les animations** (`ui_motion.gd`) : aucune inertie, la caméra se pose dans ses limites au lâcher, les trajets durent 0,08 s.

## Feuillet et zone visible

La coque expose la zone de la cité dégagée du HUD : l’espace libre entre le bandeau et ce qui occupe le bas (cartes d’activité, feuillet à son cran, onglets). Elle la calcule à partir des hauteurs visées, sans attendre la mise en page : une fiche fermée libère sa place dès l’image même. Elle fournit aussi la même zone sans le feuillet. La scène relit les deux zones à chaque image :

- au premier et au second cran du feuillet, le site choisi revient au centre de la partie visible au-dessus du feuillet s’il était cadré ou si le feuillet le recouvre ;
- le parvis, le plan et les quartiers se cadrent au centre de la cité sans feuillet ; ouvrir une fiche ou changer de cran ne les déplace pas, mais une carte d’activité qui apparaît, le bandeau ou une rotation les recadrent ;
- un cadrage manuel ne bouge pas ;
- si le feuillet ne laisse presque rien (moins de 96 points), la caméra ne bouge pas ;
- repères, cartouche guidé et étiquettes de quartier restent sous le bandeau.

## Site exigu ou ambigu

Un toucher retient les sites à moins de 47 unités. Si plusieurs sites sont presque aussi proches du doigt (écart de moins de 16 unités), une **liste de noms** s’ouvre dans la zone visible (boutons de 44 points). Le nom touché ouvre la fiche du site. Les volumes de sélection de l’Académie, de l’atelier et du comptoir restent prioritaires.

## Fichiers

- `scripts/city_camera.gd` (nouveau) : physique du geste (résistance aux limites, échantillonnage de vitesse, inertie, retour aux limites).
- `scripts/city_stage.gd` : gestes tactiles et souris, zone visible, trajets de caméra, plan, quartiers (`QUARTERS`), liste de noms, cadrage de départ (`FOUNDATION_CENTER`, `FOUNDATION_ZOOM`).
- `scripts/screens/city_screen.gd` : bandeau de la cité (`mount_bar`, `return_to_academy`, `toggle_plan`), mémoire du cadrage et de son intention.
- `scripts/interface_shell.gd` : bandeau monté sous les compteurs, `stage_view_rect()`, tailles en points.
- `scripts/safe_area.gd` : `gesture_bounds()`.
- `scripts/game.gd` : la démonstration n’impose plus son cadrage au montage (la cité le prend déjà comme cadrage de départ).
- `project.godot` : `window/ios/suppress_ui_gesture=false`.

## Recette

Contrôles automatiques dans `tests/ui_city_test.gd` (`_verify_lot4`, joué par `[verify]`), avec de vrais `InputEventScreenTouch` / `InputEventScreenDrag` injectés dans le viewport, à 430 × 932 et 390 × 844, marges sûres d’iPhone simulées (encoche 59 / 47 points, barre d’accueil 34 points). Le script `tests/city_lot4_capture.gd` les rejoue seul et prend les captures :

```powershell
& 'C:\Users\gilge\AppData\Local\Temp\Pandagart-Godot\Godot_v4.7.2-stable_win64_console.exe' --audio-driver Dummy --path . --resolution 430x932 --script res://tests/city_lot4_capture.gd -- docs/ville-v2/lot-4
```

- Bandeau : Académie et Plan en zone sûre, cinq onglets de 48 points au-dessus de la barre d’accueil, zone de cadrage entre le bandeau et les onglets.
- Départ (partie neuve et cité V) : perron, place et quatre emprises dans la zone visible.
- Sans feuillet : futaie puis atelier (emprises voisines), puis la porte de l’Académie.
- Avec feuillet : la zone visible s’arrête au feuillet, au premier puis au second cran (fiche des Recherches) ; l’emprise choisie reste visible ; l’emprise voisine et la porte de l’Académie (amenée par un vrai glissement) se choisissent au toucher ; un pincement ne ferme pas la fiche.
- Pincement : le point entre les doigts reste fixe, en écartant puis en déplaçant un doigt.
- Second doigt posé sur le bandeau pendant un glissement, pincement, reprise du glissement sans saut, lâcher au-dessus des onglets : le geste se termine sans toucher l’onglet.
- Tap : 6 unités restent un tap, 8 unités n’en sont plus un.
- Zoom : de `MIN_ZOOM` à la vue d’ensemble ; la vue se redresse en reculant.
- Plan → Les Forges, Plan → Hauts-du-Val, retour avec Académie ; Plan deux fois rend le cadrage d’avant.
- Toucher ambigu sur le plan (entre futaie et atelier) : liste des noms, le nom choisi ouvre la bonne fiche.
- Aller-retour vers les Territoires (cadrage manuel retrouvé) et vers le Marché (plan retrouvé).
- Bords système : un glissement parti de la barre d’accueil ou de la barre d’état ne déplace pas la cité.
- Inertie : vitesse au lâcher, glissement prolongé puis repos ; dépassement des limites entre 0,3 et 2 unités pendant le contact, retour progressif puis complet.
- « Réduire les animations » : pas d’inertie, caméra posée aussitôt, retour au parvis bref.

Les anciens contrôles « avec captures » de `ui_city_test.gd` tiennent compte de l’inertie et du trajet du double toucher (`settle_camera()`). `_framed_on()` vérifie désormais que le site est au centre de la zone visible.

| Capture | Ce qu’on y voit |
|---|---|
| [depart-fondation-430](depart-fondation-430.png) · [390](depart-fondation-390.png) | Partie neuve : perron, place et quatre parcelles à construire |
| [depart-430](depart-430.png) · [390](depart-390.png) | Cité V au parvis, bandeau « Académie · Parvis des Veilleurs · Plan » |
| [feuillet-futaie-430](feuillet-futaie-430.png) · [390](feuillet-futaie-390.png) | Futaie choisie, feuillet au premier cran, la futaie reste au-dessus |
| [feuillet-deploye-430](feuillet-deploye-430.png) · [390](feuillet-deploye-390.png) | Recherches au second cran |
| [pincement-430](pincement-430.png) · [390](pincement-390.png) | Après un pincement autour du parvis |
| [plan-430](plan-430.png) · [390](plan-390.png) | Plan de la cité et ses quatre raccourcis de quartier |
| [quartier-forges-430](quartier-forges-430.png) · [390](quartier-forges-390.png) | Plan → Les Forges : fours, grue et boucle des Forges |
| [choix-sites-430](choix-sites-430.png) · [390](choix-sites-390.png) | Toucher ambigu sur le plan : liste des noms |

## Limites

- Recette faite sur PC (rendu Compatibility, événements tactiles injectés). La validation sur iPhone (sensation de l’inertie, réglage de `suppress_ui_gesture`) reste à faire avec l’export réel.
- Le bandeau de la cité ajoute une ligne de 44 points sous les compteurs : la cité visible au premier cran du feuillet est plus courte d’autant (environ 200 points à 430 × 932 avec encoche).
