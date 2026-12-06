# Démarrage · captures de l’écran de chargement

Captures 430 × 932 (Windows, RTX 2080, GL Compatibility, Godot 4.7.1, pilote audio Dummy) prises par le
banc de démarrage sur une partie au rang IV :

| Capture | Instant |
|---|---|
| `chargement-debut.png` | 4 % · « Allumer les lanternes… » (scripts de la cité en tâche de fond) |
| `chargement-milieu.png` | 51 % · « Réveiller la vallée… » (cuisson de la cité, case par case) |
| `chargement-fin.png` | 100 % · « Ouvrir les portes… », juste avant l’écran titre |

```sh
Godot --path . --audio-driver Dummy --resolution 430x932 --script res://tools/startup_bench.gd -- --captures=docs/captures/chargement
```

Mesures avant et après : `docs/performance.md`, section « Démarrage · écran de chargement ».
