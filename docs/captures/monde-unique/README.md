# Un seul monde — captures 430 × 932

Captures du ticket « Un seul monde » : plus de mode solo ni « à deux », chaque iPhone est relié à sa cité de la vallée, écran d’attente hors de portée du serveur.

| Fichier | Ce qu’on voit |
| --- | --- |
| `1-titre-iphone-relie.png` | Écran titre d’un iPhone relié : la seule commande est **Entrer à l’Académie**. Aucune partie locale n’est survolée. |
| `2-titre-sans-liaison.png` | iPhone sans fichier de liaison : « Cet iPhone n’est relié à aucune cité » remplace l’entrée, sans aucun choix. |
| `3-attente-connexion.png` | Lancement : l’écran d’attente couvre la partie pendant la première connexion à la cité Eresh. |
| `4-attente-hors-de-portee.png` | Serveur injoignable : « La vallée est hors de portée », prochain essai automatique et **Réessayer maintenant**. |
| `5-partie-reprise.png` | Le serveur répond : la partie reprend seule sur la cité. |
| `6-reglages-section-vallee.png` | **⚙ Réglages → Vallée** : la cité de l’iPhone, l’état du serveur et l’accès à l’autre cité et aux caravanes, sans bouton de mode. |

Pour les refaire (fenêtre, pas en headless) :

```bash
"C:/Users/gilge/AppData/Local/Temp/Pandagart-Godot/Godot_v4.7.2-stable_win64_console.exe" --audio-driver Dummy --path . --resolution 430x932 \
  --script res://tests/monde_unique_capture.gd -- docs/captures/monde-unique
```

La procédure de liaison sur le Mac mini est dans [docs/ios.md](../../ios.md#4-un-seul-monde--relier-chaque-iphone-à-sa-cité) ; les noms des capitales dans [docs/serveur-mac.md](../../serveur-mac.md#noms-des-capitales-à-la-création-de-la-vallée).
