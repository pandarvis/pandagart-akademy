# Ville v2 · Âges de la ville — Du hameau à la cité

Idée de Kévin : « L’Académie entraîne aussi l’évolution globale de la ville. » La ville entière change de visage avec le niveau de l’Académie. Ce lot ne change aucune règle : il habille le plan.

| Académie | Âge | Ce qu’on voit dans le jeu |
|---|---|---|
| I | Hameau | Chemins de terre battue à ornières, bordures de planches. Six chaumières basses en bois ou en torchis autour des parcelles de fondation, clôtures de bois devant les maisons isolées. |
| II | Village | Chemins empierrés, bordures de moellons. Tuile et chaume mêlés, premiers étages, colombages. Premières boulangeries de décor. Puits sur la place marchande. |
| III | Bourg | Rues pavées, bordures de pierre, lanternes de rue. La tuile domine, maisons à étage, auberges. Halle couverte sur la place marchande. Palissade de bois en lisière avec un portail au bout de la grande rue. |
| IV | Petite ville | Pavés réglés à caniveau central, bordures de pierre de taille. Maisons de pierre (chaînes d’angle, assises), ardoise et tuile. Statues sur les places. Porte fortifiée dans la palissade. |
| V | Cité | Grande avenue dallée, bordures de pierre blanche, bannières aux réverbères. Ardoise et pierre presque partout. Monument sur la place marchande. Remparts crénelés et tours sur le pourtour, trois portes fortifiées. La plupart des fenêtres sont éclairées. |

## Captures

Captures 430 × 932 produites par `tests/city_ages_capture.gd`, Godot 4.7.1 (rendu Compatibility), `--audio-driver Dummy` :

Commande avec le Godot 4.7.2 standard du poste de vérification.

```powershell
& 'C:\Users\gilge\AppData\Local\Temp\Pandagart-Godot\Godot_v4.7.2-stable_win64_console.exe' --audio-driver Dummy --path . --resolution 430x932 --script res://tests/city_ages_capture.gd -- docs/ville-v2/ages
```

| Capture | Ce qu’on y voit |
|---|---|
| `vue-ensemble-age-1.png` à `vue-ensemble-age-5.png` | La même caméra aux cinq âges (centre de la ville, brume du jeu comprise). |
| `gros-plan-traverse-age-1.png`, `-3`, `-5` | La traverse de fondation et la grande rue aux âges I, III et V : terre battue, pavés, grande avenue. Les mêmes maisons gardent leur place. |
| `palissade-age-3.png` | La palissade du bourg et son portail au bout de la grande rue. |
| `porte-fortifiee-age-4.png` | La porte fortifiée de la petite ville, au même endroit. |
| `enceinte-age-5.png`, `enceinte-porte-sud-age-5.png` | Les remparts et les tours de la cité, et la porte sud derrière la placette de la Porte des Hauts. |
| `passage-age-avant.png`, `passage-age-75.png`, `passage-age-115.png`, `passage-age-apres.png` | Le passage d’âge IV → V en jeu : avant, à 0,75 s et 1,15 s (caméra reculée, onde partie de l’Académie), après. |
| `ville-niveau-5-plan.png`, `grande-cite.png`, `grande-cite-plan.png` | Les cadres de la recette du lot 1 bis, pour comparer les appels de rendu. |

## Ce qui change

- **Table des âges** (`scripts/city_ages.gd`, nouveau). Pour chaque âge : sol des rues, bordures, seuils de toiture (chaume, tuile, ardoise), seuils de murs (bois, torchis, colombage, pierre), part des maisons à étage, part des commerces, part des fenêtres éclairées, clôtures, réverbères, bannières, sorte d’enceinte. Le fichier dessine aussi les variantes des maisons de décor (toit de chaume, bardage, pierre de taille, devantures), le mobilier (puits, halle, statue, monument) et l’enceinte.
- **Une adresse ne bouge pas.** Le plan des adresses (rangs II à V) ne dépend plus que du tracé. Il est calculé une fois, puis partagé (`scripts/city_quarters.gd`). Le niveau choisit les adresses posées, l’âge choisit l’habit. Une maison garde sa place, son orientation et son emprise à tous les âges.
- **Une maison ne régresse jamais.** Chaque adresse tire une fois ses seuils de modernité. Chaque âge les compare à ses propres seuils, qui ne font que monter. Le tirage est déterministe par adresse et par âge : la même ville revient à chaque chargement.
- **Le hameau.** Au niveau I, les six maisons du plan les plus proches de l’Académie sont déjà là, en chaumières basses. Une petite clairière de la brume les montre (décor seulement : aucune parcelle ni caméra ne change).
- **Commerces de décor.** Les maisons d’échoppe du plan ouvrent boutique à partir du village. À la petite ville et à la cité, d’autres maisons des rues principales s’y ajoutent. Boulangerie (étal de pains, enseigne dorée), auberge (enseigne à chope, lanterne de porte, banc, tonneau), échoppe (auvent rayé). Nombre de commerces : 0, 2, 8, 14 puis 20.
- **Rues** (`scripts/city_streets.gd`, `scripts/city_paving.gdshader`). Le shader reçoit l’âge : terre battue, moellons (Voronoï), pavés, pavés réglés à caniveau, grande avenue dallée sur la grande rue. La demi-largeur passe par UV2. Les bordures changent de gabarit et de teinte. Les lanternes de rue arrivent au bourg, les bannières à la cité. Le parvis de l’Académie reste dallé à tout âge.
- **Enceinte.** Le tracé est un contour radial autour de tout le bâti du niveau : rues ouvertes, parcelles ouvertes, maisons avec leur cour, arrières d’îlots, repères et mobilier. Il est lissé, puis repoussé là où une pièce frôlerait le bâti. Il s’interrompt au passage de la rivière (la rivière fait douve, une tour à chaque bout). Les portes s’ouvrent au plus près de points d’appui fixes (bout de la grande rue, axe sud, chemin du nord, passage de l’est).
- **Passage d’âge** (`scripts/city_stage.gd`). Quand l’Académie monte de niveau en jeu, sous les yeux du joueur, le passage dure environ 2 s. La caméra recule (× 1,32), une onde part de l’Académie, la chaussée change derrière son liseré clair, chaque case du décor s’affaisse puis la nouvelle sort de terre, puis la caméra revient à son cadre. Si le joueur touche la caméra, le passage la lui laisse. En mouvement réduit (`scripts/ui_motion.gd`) : ni caméra ni onde, un voile bref couvre la bascule (fondu simple). Au chargement d’une sauvegarde ou au retour sur l’écran de la cité, la ville se pose directement à son âge.
- **Ce qui ne bouge pas.** Les 15 clés de sites, les rangs, les routes, les seuils, le tracé des rues et les règles du jeu. Les fichiers du lot 2 bis (`city_kit.gd`, `city_palette.gd`, `city_trades.gd`, `city_signs.gd`, `city_architecture.gd`) ne sont pas modifiés.

## Performance

- Le décor est cuit par case de 10 unités (une instance opaque et une de vitrages par case, une surface par matériau du kit), comme avant. Une maison, une cour ou un pan d’enceinte reste entier dans la case de son ancre : la case bascule d’un bloc pendant le passage.
- Pendant un passage d’âge, le nouveau décor se construit par cases dans `_process`, avec un budget de 6 ms par image, dans l’ordre de l’onde. La synchronisation ne fait que lancer le passage.
- Appels de rendu, mêmes cadres que la recette du lot 1 bis :

| Cadre (niveau V) | Avant (commit `eebac49`, relevé de nouveau) | Après | Écart |
|---|---:|---:|---:|
| Niveau V, plan | 518 | 547 | +5,6 % |
| Grande cité | 705 | 757 | +7,4 % |
| Grande cité, plan | 522 | 562 | +7,7 % |

L’écart vient surtout des cases du pourtour, que l’enceinte occupe seule. Pendant les 2 s d’un passage d’âge, l’ancien et le nouveau décor coexistent.

## Contrôles automatiques (dans `[verify]`)

- `tests/city_progress_test.gd`, `_check_city_ages` et `_check_enclosure` :
  - chaque âge a son sol et ses bordures ; le réseau posé porte l’âge dans son shader et ses bordures ; lanternes de rue à partir du bourg ;
  - la même cité habillée aux cinq âges a cinq répartitions de toitures différentes (chaume seul au hameau, tuile au bourg, ardoise et pierre à la cité) ;
  - une même adresse garde position, orientation et emprise d’un âge à l’autre et quand la cité grandit ; aucune maison ne régresse ;
  - le hameau a quelques chaumières basses, sans commerce ; les commerces se multiplient avec l’âge ;
  - puits, halle, statues et monument à leur âge, sur leur place et hors des rues ;
  - enceinte : palissade (III), porte fortifiée (IV), remparts, tours et portes (V) ; aucune pièce ne coupe une rue ouverte, une parcelle, une maison ou une cour ; aucune n’entre dans la rivière ; toutes les maisons et parcelles ouvertes sont dedans.
- `tests/ui_city_test.gd`, `_verify_age_passage` : une sauvegarde de rang III se rouvre à l’âge III sans passage ; une montée en jeu lance le passage, la caméra recule puis revient, le décor bascule par vagues, la chaussée finit au nouvel âge ; en mouvement réduit, un voile et une caméra immobile.
- Les contrôles existants de liaison des portes, de seuils dans les bordures et de non-chevauchement passent toujours.
