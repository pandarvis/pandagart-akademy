# Vallée v3 · vraie géographie · captures de contrôle

Captures 430 × 932 de l’onglet Territoires, HUD complet, sur une vallée à deux neuve en
géographie `vallee-3` (chaque siège tient son premier anneau pour que ses terres se lisent).
Même chemin que le client d’une vallée : instantané de `valley_session`, profil actif posé par
`Map.use_map`. Lumière de juin à 11 h, pour que la neige de décembre ne recouvre pas les
régions. Rendu GL Compatibility, Godot 4.7.1, Windows, pilote audio Dummy.

Commande avec le Godot 4.7.2 standard du poste de vérification.

```sh
"C:/Users/gilge/AppData/Local/Temp/Pandagart-Godot/Godot_v4.7.2-stable_win64_console.exe" --audio-driver Dummy --rendering-method gl_compatibility \
  --resolution 430x932 --path . res://tools/geography/valley_v3_capture.tscn -- --geography-capture
```

| Capture | Contrôle |
|---|---|
| `01-vallee` | Vallée entière : une seule grande île, côte nette, îlots au large, haute mer autour ; régions d’un seul tenant (landes du nord-est, forêts du sud-ouest et du centre-est, chaînes de l’ouest), lacs et rivières jusqu’à la mer |
| `02-terres-pandagart` | Terres du siège 1 : forêt à l’est, collines et fer au nord, prés et ferme au sud, la rivière de l’est en ruban |
| `03-terres-lunargent` | Terres du siège 2 : le même berceau en symétrie centrale (forêt à l’ouest, chaîne au sud) |
| `04-region-foret` | La plus grande forêt (`-26:17`, plus de 500 cases) autour de Haut-Regain, lisière éclaircie vers la plaine et la côte |
| `05-chaine-montagnes` | La plus longue chaîne (`-9:-10`, plus de 100 cases) entre Cendrecime et Lunargent, bordée de collines |
| `06-chaine-detail` | La même chaîne de plus près : transitions douces entre montagne, colline et plaine |

`mesures.json` donne la case visée, la taille de chaque zone et les appels de rendu.
