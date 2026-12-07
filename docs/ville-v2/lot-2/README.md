# Ville v2 · Lot 2 — Modèles des 13 familles, kit de matériaux et maisons de décor variées

Captures 430 × 932 produites par `tests/city_models_capture.gd`, Godot 4.7.1 (rendu Compatibility), `--audio-driver Dummy`, interface masquée :

Commande avec le Godot 4.7.2 standard du poste de vérification.

```powershell
& 'C:\Users\gilge\AppData\Local\Temp\Pandagart-Godot\Godot_v4.7.2-stable_win64_console.exe' --audio-driver Dummy --path . --resolution 430x932 --script res://tests/city_models_capture.gd -- docs/ville-v2/lot-2
```

| Capture | Ce qu’on y voit | À comparer avec |
|---|---|---|
| `rue-de-la-futaie.png` | Cité V, caméra de rue (≈ 7 unités de large) : Académie, fontaine, futaie, serre, atelier, jardin et maisons de décor | `ville/maquettes/rue.png` |
| `atelier-niveaux.png` | L’atelier d’alchimie aux niveaux I à V, même caméra (planche) | `ville/maquettes/atelier-niveaux.png` |
| `atelier-niveau-1.png` … `atelier-niveau-5.png` | Les cinq cadres complets de la planche | — |
| `grande-cite.png` | Grande cité dézoomée : maisons de décor variées (gabarits, toits, enduits, jardinets) | `ville/maquettes/grande-ville.png`, `docs/ville-v2/lot-1/ville-demo-390x844.png` (avant) |
| `grande-cite-plan.png` | Vue d’ensemble du rang V | `ville/maquettes/vue-ensemble.png` |
| `maisons-des-hauts.png`, `maisons-des-forges.png`, `place-marchande.png` | Gros plans de maisons de décor dans trois quartiers (Hauts, Forges, place marchande) | `ville/maquettes/quartier-residentiel.png` |
| `gros-plan-maison.png`, `gros-plan-serre.png`, `gros-plan-forge.png` | Maison, serre et forge aux niveaux I (haut) et V (bas), même lumière | `avant-apres-maison.png`, `avant-apres-serre.png`, `avant-apres-forge.png` |
| `catalogue-niveau-1.png`, `catalogue-niveau-5.png` | Les 13 familles au niveau I puis V : silhouette, dominante et enseigne de métier | `ville/catalogue-hd.png` |

Contrôles automatiques (dans `[verify]`) : `tests/city_progress_test.gd`
- `_check_trade_models` reprend `ville/verifier.gd --modeles-ville` sur les modèles du jeu : 13 familles × 5 niveaux = 65 variantes, chacune non vide, avec son enseigne (signe annoncé par `Palette.FAMILIES`) au faîte de la silhouette, sa dominante, au plus une surface par matériau du kit partagé et plus de géométrie à chaque niveau.
- `_check_house_variety` : même tirage à chaque chargement et quand la cité s’agrandit, quatre gabarits, au moins sept enduits et sept toitures, appentis, jardinets, potagers, cheminées, décalages et colombages, peu de voisines jumelles, emprises respectées, enduits plus clairs que la chaussée, décor cuit par secteur.
