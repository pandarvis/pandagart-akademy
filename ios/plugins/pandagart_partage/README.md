# Plugin iOS « PandagartPartage » (feuille de partage du mode photo)

Le mode photo de la cité (`scripts/screens/city_photo.gd`) ouvre la feuille de partage native d’iOS :
**Messages**, **AirDrop**, **Enregistrer l’image** (dans Photos), Mail… Le joueur peut envoyer sa ville à un
proche ou la garder dans sa photothèque.

**Sans en-tête Godot.** `pandagart_partage.mm` n’inclut que Foundation et UIKit. L’export iOS de Godot appelle
`pandagart_partage_init()` et `pandagart_partage_deinit()` (fonctions C++, pas `extern "C"`), déclarées dans
`pandagart_partage.gdip`. Le jeu et le plugin dialoguent par fichiers, comme pour les notifications.

## Contrat avec le jeu

Tout se passe dans `Documents/partage/` (`user://partage/` côté jeu, `scripts/photo_share.gd`) :

1. **`pret.json`** — écrit par le plugin à chaque lancement : `{"format": 1, "plugin": "PandagartPartage"}`.
   Sans ce fichier, le jeu ne tente pas le partage et garde le repli (capture d’écran système).
2. **La photo** — le jeu écrit `Pandagart-<date>.png`, puis **`demande.json`** (écrit à côté puis renommé, donc
   jamais lu à moitié) :

   ```json
   {"format": 1, "identifiant": "photo-1800000000-123456", "chemin": "Pandagart-2026-12-03T18-30-00-123.png"}
   ```

   `chemin` est le nom du fichier dans `Documents/partage/` (le plugin ne garde que le dernier composant).
3. **Prise de la demande** — un `NSTimer` sur le fil principal (toutes les 0,3 s) voit `demande.json`, le
   supprime (accusé de réception), puis présente `UIActivityViewController` depuis le contrôleur au premier plan.
4. **`partage-resultat.json`** — écrit quand la feuille se ferme ; la photo est supprimée 3 s plus tard :

   ```json
   {"format": 1, "identifiant": "photo-1800000000-123456", "etat": "termine", "activite": "com.apple.UIKit.activity.Message"}
   ```

   `etat` : `termine` (envoyée, enregistrée…), `annule` (feuille fermée sans rien choisir) ou `erreur`
   (demande illisible, aucun contrôleur au premier plan, échec signalé par iOS).

Côté jeu : `termine` affiche « Photo partagée », `annule` n’affiche rien, `erreur` revient au repli. Si la
demande n’est pas prise dans les 3 s (`pret.json` resté d’un ancien lancement, plugin absent de cette app), le
jeu la retire, supprime `pret.json` et revient au repli.

Au lancement, le plugin supprime une `demande.json` restée d’un lancement précédent : la feuille ne s’ouvre
jamais d’elle-même.

## Photos

**Enregistrer l’image** exige `NSPhotoLibraryAddUsageDescription` dans `Info.plist`. Le préréglage iOS de
`export_presets.cfg` l’ajoute (`application/additional_plist_content`) : « Pandagart enregistre les photos de
votre cité dans Photos. » iOS pose la question au premier enregistrement.

## Construire et vérifier

`tools/macos/deployer.sh` compile ce plugin (`tools/macos/plugins-ios.sh`) et l’active dans la copie d’export.
Si la compilation échoue, l’app est exportée sans lui : le mode photo garde la capture d’écran système et le
résumé le signale. Vérification sur le Mac : `bash tools/macos/plugins-ios.sh --verifier` (voir `docs/ios.md`,
section 9).
