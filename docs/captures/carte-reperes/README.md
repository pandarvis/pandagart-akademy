# Carte · repères de ressources en vue locale · avant / après

Bug vu par Kévin sur la version PC (2026-12-06) : en vue locale de l’écran Territoires, les repères
ronds des ressources n’apparaissaient que sur un petit groupe de cases au centre de l’écran, et ce
groupe suivait le glissement.

Cause : `hex_atlas.gd` (`_plan_secondary`) traitait les gisements comme les armées et les
caravanes. Un budget commun de 8 repères (6 en région) était rempli par les candidats les plus
proches du centre de l’écran. En vue locale, presque chaque case porte une ressource : les
8 places partaient aux cases centrales, d’où la tache de 3 × 3 cases. Le centre change à chaque
image d’un glissement, donc la tache le suivait.

Correction :

- En vue locale, chaque case à ressource visible porte son repère, plus une marge d’un repère
  autour de l’écran. Le repère est toujours au même endroit dans sa case (au bas de la case,
  sous le relief ; à côté du dessin pour une ville). Il n’y a ni budget ni tri par distance.
  Les cases font au moins 42 pt de large en vue locale et les repères 23 pt : deux repères
  voisins ne se chevauchent jamais.
- Le budget de 6 / 8 repères ne vaut plus que pour les armées et les caravanes. Elles se
  dessinent au-dessus des gisements et gardent la priorité au toucher.
- Performance : la liste des gisements (position monde comprise) n’est relue que quand la
  fenêtre de cases retenue ou les terres changent. Pendant un geste, elle est seulement
  projetée à l’écran. Le disque et le liseré sont cuits une seule fois dans une texture
  partagée. Les emblèmes sont rangés par ressource, ce qui donne un lot de rendu par texture.
- Vue régionale : affichage sobre et homogène, sans gisement (armées en marche, sièges et
  caravanes seulement), comme avant.
- Bandeau « Val des Brumes » : il reste toujours affiché pendant le glissement et le
  pincement. Avec le code actuel, sa visibilité dépend seulement de l’onglet
  (`map_screen.gd`, `sync_header`). Le cadre entier ne se cache que quand une cité s’ouvre en
  plein écran (`game.gd`, `render`). Un vrai glissement à la souris ne l’a jamais fait
  disparaître, ni dans les captures ni dans le test. Un geste de moins de 6 pt est compté
  comme un toucher : sur une ville, il ouvre la fiche plein écran de la cité. C’est peut-être
  ce que montrait la capture. Le test vérifie maintenant que le bandeau reste visible et à sa
  place pendant un glissement, après le glissement et après un pincement.

## Captures (430 × 932, GL Compatibility, Godot 4.7.1, Windows, pilote audio Dummy)

Commande avec le Godot 4.7.2 standard du poste de vérification.

```sh
"C:/Users/gilge/AppData/Local/Temp/Pandagart-Godot/Godot_v4.7.2-stable_win64_console.exe" --audio-driver Dummy --rendering-method gl_compatibility \
  --resolution 430x932 --path . res://tools/map_markers_capture.tscn -- --markers-capture apres
```

C’est une nouvelle partie (géographie courante), avec la lumière de juin à 11 h. Le
glissement est un vrai glissement à la souris de 54 pt, bouton tenu pendant la capture
`2-pendant-le-glissement`.

| Capture | Avant | Après |
|---|---|---|
| `1-vue-locale` | 7 repères pour 112 cases à ressource visibles, autour de la capitale | 112 / 112 |
| `2-pendant-le-glissement` | 7 / 112, la tache a suivi le centre | 112 / 112, chaque repère reste dans sa case |
| `3-apres-le-glissement` | 7 / 112 | 112 / 112 |
| `4-plus-loin` | 7 / 107 | 107 / 107 |
| `5-region` | aucun gisement | aucun gisement (vue sobre) |

Le bandeau est visible sur les dix captures, toujours au même endroit
(`[P: (8, 0), S: (414, 55)]`). Le détail est dans `avant/mesures.json` et `apres/mesures.json`.

Appels de rendu par image, mesurés par l’outil de capture : 113 à 115 avant, 78 à 81 après
en vue locale. La première version de la correction dessinait des disques lissés et montait à
765 appels. La pastille en texture partagée a corrigé ce coût.

## Banc (`tools/perf_probe.gd`, 390 × 844, GL Compatibility, i9-9900K)

| Scénario | Avant | Après |
|---|---|---|
| zoom serré au repos | p50 0,85 ms · 102 appels | p50 0,78 ms · 66 appels |
| glissement à 0,80 (vue locale) | p50 5,90 ms · p95 7,81 ms · 93,9 appels | p50 2,92 ms · p95 5,39 ms · 58,5 appels |
| zoom continu | p50 6,78 ms · p95 16,16 ms · 131,2 appels | p50 3,86 ms · p95 8,31 ms · 105,8 appels |

Le glissement est plus rapide parce que l’ancien code triait, à chaque image, tous les
gisements de la fenêtre de cases par distance au centre. Les valeurs « max » d’une seule
image varient d’une mesure à l’autre et ne sont pas comparées ici.
