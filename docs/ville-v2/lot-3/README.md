# Ville v2 · Lot 3 — Les parcelles, chantiers et déblocages branchés sur la vraie partie

Référence : lot 3 de `ville/TICKETS.md` et `ville/maquettes/quatre-etats.png`. Aucune règle, aucun coût, aucune durée ne change.

## Inventaire avant le lot

Une bonne partie du branchement existait déjà (lots Cité C et D, lots 1 à 2 bis). Ces éléments sont conservés tels quels :

- `city_screen.gd` `sync_stage()` passait déjà au décor les niveaux, les affectations réelles (`World.lots`, `World.lot_levels`), le chantier actif et `World.lot_unlocked()`.
- Les fiches des quatre états existaient : « Sous la brume », « Parcelle à construire » (liste tirée de `World.available_buildings()`), « En construction » et la fiche du bâtiment avec son niveau.
- Le décor posait déjà le modèle de chaque lot à son rang. Il ne reconstruisait que le site dont le modèle changeait.
- Le voile ouvrait déjà ses clairières sur les îlots, les corridors et les dessertes des anciens lots. Les repères à cadenas et les repères de chantier existaient.
- En vallée, l’ordre partait déjà au serveur sans modifier la partie locale : le chantier attendait l’instantané accepté.

## Ce que le lot ajoute

| Point du ticket | Avant | Maintenant |
|---|---|---|
| Verrouillée | Site caché ; repère 2D à cadenas | **Borne** de pierre et cadenas de laiton (kit de `ville/parcelles.gd`) sur chaque site du prochain anneau. Un **halo** du voile (`valley_fog.gdshader`, `halos[]`) la laisse voir dans la brume, qui ne s’ouvre pas. |
| Libre | Sol et quatre piquets | Sol préparé, piquets, **cordeau**, sillons et **panneau « + »** tourné vers la caméra. |
| Chantier | Échafaudage sommaire, pour une construction neuve seulement | **Échafaudage contreventé** avec platelages, échelle et bois livré. Une **amélioration** dresse aussi un échafaudage contre la façade : le bâtiment garde son rang jusqu’à la livraison. |
| Bâtie | Modèle au rang ; mur, caserne, infirmerie et écurie gardaient l’ancienne silhouette | Les services sans famille propre prennent l’habit de la **forge** (mur, caserne) ou de la **maison** (infirmerie, écurie). |
| Dernier niveau | Brume très légère (0,035) | Le voile **se retire** : densité 0, puis sa surface n’est plus dessinée. |
| Cartouche guidé | — | **Un seul cartouche** à la fondation (« + Futaie »). Avec Iris, il suit le site de son étape de construction (`Route.city_site`). Sans guide, il montre le premier bâtiment de fondation à bâtir. Il ne s’affiche ni pendant l’accueil d’Iris, ni pendant un chantier, ni sous une fiche ouverte. Un toucher dessus ouvre la fiche du site. |
| Invalidation | Le site entier était reconstruit, échafaudage compris | Chaque site a des enfants séparés : `Parcelle`, `Echafaudage`, `Panneau`, `Borne`. Lancer un chantier ajoute seulement l’échafaudage. Une livraison reconstruit seulement la parcelle du lot. Le réseau et le décor ne bougent pas. |
| Déblocage d’un anneau | Réseau (20 à 190 ms), Académie (25 à 35 ms) et choix du décor (15 à 60 ms) construits dans l’image de transition | Ces modules se préparent **hors de l’arbre**, sous le budget de 6 ms par image, puis remplacent les anciens d’un bloc. Le choix des pièces du passage d’âge se fait à l’image suivante. L’état (rang, accès, voile) suit le modèle à l’image même. |
| Vallée, premier instantané | La cité restait sur l’ancienne partie jusqu’au rendu suivant si elle était déjà à l’écran | La cité se redessine sur l’instantané accepté (`game.gd`). |

Mesures sur PC (RTX 2080, Compatibility), passage de l’Académie IV → V à l’écran :

- Avant : environ 280 ms dans l’image de transition (réseau 190 ms, Académie 31 ms, choix du décor 15 à 60 ms).
- Après : environ 14 ms dans l’image de transition. Les modules se préparent ensuite en 87 étapes sur les images suivantes. Les étapes les plus longues sont l’Académie et la cuisson de la maçonnerie (environ 35 ms chacune).

Ces étapes ne sont pas encore découpées plus finement. Le lot 6 prévoit le profilage sur iPhone.

## Fichiers

- `scripts/city_stage.gd` : états de parcelle (`site_state()`), borne, panneau, échafaudages, file de préparation (`pending_builds()`, `flush_builds()`), halos, retrait du voile (`veil_retired()`) et cartouche guidé (`guide_site`, `guide_visible()`).
- `scripts/screens/city_screen.gd` : `sync_stage()` passe aussi le site du cartouche (`foundation_guide_site()`, `refresh_guide()`).
- *Retiré depuis (« sans Iris ») : le cartouche guidé (`guide_site`, `guide_visible()`, `foundation_guide_site()`, `refresh_guide()`) n’existe plus ; voir `docs/captures/sans-iris/`.*
- `scripts/city_streets.gd` : `road_network_steps()` découpe le réseau en étapes courtes. `road_network()` les enchaîne comme avant.
- `scripts/valley_fog.gdshader` : halos des bornes.
- `scripts/tutorial/guide.gd` : une ligne. Quand Iris change d’étape, le cartouche suit. Le tutoriel ne change pas.
- `scripts/game.gd` : le premier instantané de vallée redessine la cité déjà affichée.

## Recette

Contrôles automatiques dans `tests/ui_city_test.gd` (`_verify_lot3`, joué par `[verify]`). Le script `tests/city_lot3_capture.gd` les rejoue seul et prend les captures :

```powershell
& 'C:\Users\gilge\AppData\Local\Temp\Pandagart-Godot\Godot_v4.7.2-stable_win64_console.exe' --audio-driver Dummy --path . --resolution 430x932 --script res://tests/city_lot3_capture.gd -- docs/ville-v2/lot-3
```

- **Quatre états sur une même adresse (le Belvédère)** : sous le voile (borne, halo, fiche « Académie niveau 2 »), déblocage en jeu (modules préparés sur les images suivantes, seule l’Académie reconstruite), à construire (cordeau, panneau, liste = `World.available_buildings()`, voie desservie), chantier sur confirmation du modèle (échafaudage seul, aucune emprise reconstruite), bâtie au niveau I, puis amélioration et niveau II. Rechargement pendant une amélioration : échafaudage, niveau et accès reconstitués, sans passage d’âge. Niveau V : voile retiré, plus aucune borne.
- **Ordres refusés** : en solo (un chantier est déjà en cours) et en vallée (refus du serveur). Aucun échafaudage n’apparaît.
- **Ancienne partie avec construction active** : Académie I, carrière des Rives au niveau II, marché au Clos (ancien choix hors quartier) et chantier actif sur la Porte. Les trois lots restent accessibles et desservis depuis le perron. Le chantier garde son échafaudage. La fiche d’un lot libre propose les choix de `World.available_buildings()`, anciens choix compris.
- **Reprise après absence** : l’Académie livrée pendant l’absence ouvre l’anneau au chargement, sans passage d’âge, et les bornes passent à l’anneau suivant. Un chantier encore en cours garde son échafaudage.
- **Deux clients en vallée** : pas d’échafaudage avant l’instantané accepté. L’instantané dresse le chantier chez les deux clients, et la livraison leur parvient à tous les deux.
- **Cartouche** : un seul, sur la futaie puis sur la serre, aucun pendant un chantier ni après la fondation. Avec Iris, il désigne le site de son étape.

| Capture | Ce qu’on y voit |
|---|---|
| `etat-1-sous-le-voile.png` | Borne et cadenas de laiton dans la brume (Académie I). |
| `etat-2-a-construire.png` | Sol préparé, cordeau et panneau (Académie II). |
| `etat-3-en-chantier.png` | Échafaudage contreventé, échelle et bois livré après confirmation du modèle. |
| `etat-4-marche-ouvert.png` | Le marché livré au niveau I. |
| `amelioration-en-cours.png`, `marche-niveau-2.png` | Échafaudage contre le marché, puis le marché au niveau II. |
| `cartouche-fondation.png`, `cartouche-avec-iris.png` | Le cartouche unique de la fondation, sans guide et avec Iris. |
| `ancienne-partie-rives.png` | La carrière des Rives d’une ancienne partie, desservie à l’Académie I. |
| `reprise-apres-absence-rapport.png`, `reprise-apres-absence.png` | Retour après deux heures : rapport d’absence, puis l’anneau ouvert. |
| `vallee-livraison-client-a.png`, `vallee-livraison-client-b.png` | La même livraison reçue par les deux clients. |
