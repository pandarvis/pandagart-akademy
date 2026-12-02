# Ville v2 · Lot 1 — Tracé des rues et parcelles

Captures 430 × 932 produites par `tests/ui_city_test.gd` (`_verify_city_levels`), Godot 4.7.1, `--audio-driver Dummy` :

```powershell
Godot_v4.7.1-stable_mono_win64_console.exe --audio-driver Dummy --path . --resolution 430x932 --script res://tests/ui_city_test.gd -- <dossier>
```

| Capture | À comparer avec |
|---|---|
| `ville-niveau-1-perron.png` — fondation : Académie seule, parvis, trois marches, traverse et quatre emprises | `ville/maquettes/depart.png` |
| `ville-niveau-5-plan.png` — rang V : cultures et moulin au nord-ouest, Forges et quai, place marchande, pont, Hauts | `ville/maquettes/grande-ville.png`, `vue-ensemble.png` |
| `ville-niveau-2-plan.png` à `ville-niveau-4-plan.png` | ouverture progressive des îlots et corridors |
| `ville-zoom-*.png` — zoom maximal : parvis et marches, seuils de la traverse, carrefours des Forges, pont (parapets, piles) | `ville/maquettes/rue.png` |
| `ville-ancienne-partie.png` — Académie I avec le Belvédère déjà bâti : desserte ponctuelle par la place marchande | — |
| `ville-demo-390x844.png` — ville de démonstration (`--ville-finie`) | `ville/maquettes/grande-ville.png` |

Les modèles des bâtiments, l’animation des cultures et les habitants restent ceux du jeu : ils relèvent des lots 2, 3 et 5.
