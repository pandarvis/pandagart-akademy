# Faire tourner la vallée sur le Mac mini

## 1. Installer le serveur

1. Sur le Mac mini, ouvre la session qui hébergera la vallée. Installe **Godot 4.7.2 standard** (build officiel `4.7.2.stable.official.ed1daf0bf`) dans **Applications**. Mayhem vérifie le projet avec ce même build sur Windows.
2. Place le projet dans un dossier que tu peux garder au même endroit, par exemple `~/Jeux/Pandagart`. Ouvre `project.godot` dans Godot et attends la fin de l’import des ressources. Ferme l’ancien serveur manuel s’il tourne encore dans un Terminal.
3. Depuis le dossier qui contient `project.godot`, lance cette commande dans Terminal, avec ton compte habituel et sans `sudo`.

   ```bash
   bash tools/macos/installer-serveur.sh
   ```

4. Saisis un code différent pour chaque cité, de 6 à 128 caractères. Les caractères saisis restent masqués. Personne ne les tape sur les iPhone : le déploiement les relit dans le LaunchAgent et les dépose avec la liaison de chaque iPhone ([relier chaque iPhone à sa cité](ios.md#4-un-seul-monde--relier-chaque-iphone-à-sa-cité)). Si `PANDAGART_CITE_1` et `PANDAGART_CITE_2` sont déjà présentes dans l’environnement, le script utilise leurs valeurs.
5. Attends que l’installateur confirme que la vallée est prête. Il affiche l’adresse IP locale du Mac et le port **UDP 24422**. Tu peux alors fermer Terminal. Si macOS demande une autorisation réseau, autorise les connexions entrantes pour Godot sur ton réseau domestique.

Le fichier installé dans `~/Library/LaunchAgents/com.pandagart.vallee.plist` contient les codes en clair. Garde ce fichier privé.

### Noms des capitales à la création de la vallée

À la création d’une vallée neuve, les deux capitales portent les noms choisis par les joueurs : **Eresh** pour la Cité 1 (Kévin) et **Guira** pour la Cité 2. Le serveur les lit dans sa configuration locale, jamais dans le dépôt. Sans réglage, elles s’appellent Pandagart et Lunargent. Le nom du jeu, « Pandagart Akademy », ne change pas.

1. Ajoute ces deux lignes à `~/.config/pandagart/deploiement.conf` (le fichier de la liaison des iPhone, privé avec `chmod 600`). Un nom contenant des espaces se met entre guillemets.

   ```ini
   CAPITALE_1=Eresh
   CAPITALE_2=Guira
   ```

2. Réinstalle le serveur (`bash tools/macos/installer-serveur.sh`, ou un déploiement avec serveur) : l’installateur copie ces noms dans le LaunchAgent `com.pandagart.vallee` (variables `PANDAGART_CAPITALE_1` et `PANDAGART_CAPITALE_2`). Des variables `PANDAGART_CAPITALE_1/2` présentes dans l’environnement de l’installateur passent avant la configuration.
3. Les noms s’appliquent **seulement à la création** de la vallée (premier démarrage sans `carte-vallee.json`, par exemple après la remise à zéro complète). Le journal l’affiche : `Vallée · capitale de la Cité 1 : Eresh`. Un redémarrage ne renomme jamais une vallée existante.
4. Chaque joueur peut toujours renommer sa capitale en jeu (fiche de la capitale, **Renommer**), avec les mêmes règles : 2 à 24 caractères, nom unique dans la vallée. Un nom refusé par ces règles est ignoré (message dans le journal) et la capitale garde son nom par défaut.

## 2. Vérifier le serveur et lire le journal

Depuis le dossier du jeu, lance la commande suivante. Elle indique si Godot tourne et affiche l’adresse locale et les 20 dernières lignes du journal.

```bash
bash tools/macos/etat-serveur.sh
```

Pour suivre le journal en direct, utilise la commande ci-dessous. **Ctrl+C** quitte la lecture du journal.

```bash
tail -f "$HOME/Library/Logs/Pandagart/vallee.log"
```

« vallée prête » confirme le démarrage du serveur. Si l’installation dépasse le délai d’une minute, regarde les dernières erreurs du journal. Vérifie que le port UDP 24422 est libre et que ton compte peut écrire dans le dossier des sauvegardes. Pour vérifier l’accès depuis le réseau, connecte les deux iPhone au même réseau local que le Mac et ouvre le jeu sur chaque iPhone relié. [Relier chaque iPhone à sa cité](ios.md#4-un-seul-monde--relier-chaque-iphone-à-sa-cité)

## 3. Faire repartir la vallée après un redémarrage

macOS charge le LaunchAgent à l’ouverture de la session qui a installé le serveur. Tant que cette session reste ouverte, macOS relance Godot s’il s’arrête. Après un redémarrage, ouvre cette session pour que la vallée reparte. Pour que les iPhone puissent se connecter à tout moment, laisse le Mac éveillé et relié au réseau.

Pour que cette étape se fasse toute seule sur macOS Ventura ou plus récent, va dans **Réglages Système → Utilisateurs et groupes → Se connecter automatiquement en tant que**. Sélectionne le compte qui héberge la vallée et saisis son mot de passe. Sur les anciennes versions de macOS, ce réglage se trouve dans **Préférences Système → Utilisateurs et groupes → Options de connexion**. FileVault ou une règle de gestion du Mac peuvent griser ce réglage. L’ouverture automatique donne accès à la session à toute personne qui peut redémarrer le Mac. [Guide Apple](https://support.apple.com/fr-fr/102316)

Si tu veux démarrer sans ouvrir de session, un **LaunchDaemon** peut démarrer au niveau système après le démarrage de macOS. Sa mise en place demande des droits administrateur. Il faut configurer un compte de service et lui donner accès au projet, aux journaux et aux sauvegardes. Pour retrouver les parties existantes sous ce compte, copie le dossier `vallee` et indique son chemin absolu dans `PANDAGART_VALLEY_DIR`. Désinstalle le LaunchAgent avant de basculer pour libérer le port. Le disque doit être déverrouillé pour que macOS puisse démarrer. Les scripts de ce guide installent le LaunchAgent utilisateur. [Guide Apple sur launchd](https://developer.apple.com/library/archive/documentation/MacOSX/Conceptual/BPSystemStartup/Chapters/CreatingLaunchdJobs.html)

Une fois le démarrage configuré, ferme les deux apps, redémarre le Mac et rouvre les apps. Pendant le redémarrage, elles affichent « La vallée est hors de portée » et reprennent seules dès que le serveur répond. Vérifie que chaque cité retrouve sa progression depuis `carte-vallee.json`. Si l’adresse du Mac a changé, relance la liaison sur le Mac avec `bash tools/macos/relier-iphones.sh` (ou fixe `VALLEE_ADRESSE` dans `~/.config/pandagart/deploiement.conf`). [Essai sur le Mac mini et les deux iPhone](ios.md#essai-sur-le-mac-mini-et-les-deux-iphone)

## 4. Copier ou restaurer les sauvegardes

Les deux cités et la carte partagée sont sauvegardées dans ce dossier du compte qui héberge le serveur. [Emplacement des données Godot](https://docs.godotengine.org/en/stable/tutorials/io/data_paths.html)

```text
~/Library/Application Support/Godot/app_userdata/Pandagart Akademy/vallee
```

1. Demande aux deux joueurs de quitter la vallée, puis arrête le serveur avec la commande de désinstallation ci-dessous.
2. Dans le Finder, appuie sur **Maj+Cmd+G** et colle le chemin ci-dessus. Copie le dossier `vallee` entier vers ton dossier de sauvegarde ou un disque externe.
3. Pour restaurer une copie, arrête le serveur, renomme le dossier `vallee` actuel pour le garder de côté, puis place la copie au même emplacement sous le nom `vallee`.
4. Relance l’installation avec les mêmes codes pour remettre la vallée en service.

## 5. Mettre à jour après une nouvelle version du jeu

1. Fais une copie des sauvegardes en suivant les étapes 1 et 2 ci-dessus.
2. Mets le projet à jour, ouvre `project.godot` dans Godot et attends la fin de l’import.
3. Relance `bash tools/macos/installer-serveur.sh` avec les mêmes codes, puis vérifie l’état et reconnecte les deux iPhone. Si tu as déplacé le projet ou remplacé Godot, l’installateur enregistre leurs nouveaux chemins.

Tu peux aussi relancer l’installateur sur un serveur déjà installé. Il recharge le LaunchAgent avec les chemins et les codes saisis.

## Mettre à jour à distance et garder l'app valide

Sur le Mac mini, ouvre la session graphique qui héberge la vallée. Termine le premier branchement des deux iPhone, leur configuration Wi-Fi et la signature dans Xcode, puis crée le fichier de configuration local. [Préparer les iPhone et la signature](ios.md#mettre-à-jour-à-distance-et-garder-lapp-valide)

Depuis le dossier du jeu, installe le LaunchAgent de déploiement une fois dans cette session.

```bash
bash tools/macos/installer-deploiement.sh
```

Ensuite, connecte-toi en SSH avec le même compte macOS. Quand les joueurs ont quitté la vallée, lance la commande suivante.

```bash
cd "$HOME/Jeux/Pandagart" && bash tools/macos/lancer-deploiement.sh
```

La commande demande à macOS de lancer le déploiement dans la session graphique, où Xcode peut accéder au trousseau. Elle suit le journal et affiche le résumé à la fin. Le déploiement récupère la nouvelle version avec `git pull --ff-only`, importe le jeu et redémarre la vallée avec les codes relus dans son LaunchAgent. Après confirmation que la vallée est prête, il signe et installe l’app sur les iPhone joignables. Après chaque installation, il relie l’iPhone à sa cité (ligne `SIEGE_<UDID>` de `~/.config/pandagart/deploiement.conf`) en déposant le fichier de liaison dans l’app. [Relier chaque iPhone à sa cité](ios.md#4-un-seul-monde--relier-chaque-iphone-à-sa-cité) Laisse la session graphique ouverte et le Mac éveillé.

Tous les 6 jours, le LaunchAgent reconstruit et réinstalle l’app iOS depuis le projet déjà présent. À chaque nouvelle version du jeu et avant l’expiration du profil de signature, le script fait créer un profil neuf par Xcode et archive l’ancien dans `~/Jeux/profils-ios-anciens/`. Si Xcode ne peut pas créer ce profil (compte Apple inaccessible), le script signe avec le profil actuel quand celui-ci reste valable au moins 24 h. [Profil de signature neuf à chaque version](ios.md#profil-de-signature-neuf-à-chaque-version) Ce passage laisse tourner la vallée et reporte l’installation sur les iPhone où Pandagart est ouvert. Pour déclencher ce même passage iOS à la demande, lance la commande suivante.

```bash
launchctl kickstart "gui/$(id -u)/com.pandagart.deploiement"
```

Le journal complet se trouve dans `~/Library/Logs/Pandagart/deploiement.log`. Le fichier `~/Library/Logs/Pandagart/deploiement-dernier.txt` donne la date, le commit et les résultats des iPhone. Si un iPhone est indiqué comme non joignable, déverrouille-le, même en Wi-Fi, puis relance le passage iOS. Pour retirer le passage automatique, utilise `bash tools/macos/desinstaller-deploiement.sh`.

Si Git signale un conflit sur les réglages d’export, compare le fichier `export_presets.cfg` avec la copie locale indiquée dans le résumé. Réapplique les réglages nécessaires dans le nouveau fichier et garde l’identifiant d’équipe dans la configuration locale. Une fois la reprise terminée, retire la copie de son dossier et relance le déploiement complet.

## 6. Désinstaller

Depuis le dossier du jeu, lance la commande suivante.

```bash
bash tools/macos/desinstaller-serveur.sh
```

Elle arrête le serveur et retire son démarrage automatique. Les sauvegardes et le journal restent sur le Mac. Si tu avais activé l’ouverture automatique de session pour la vallée, tu peux la désactiver dans **Utilisateurs et groupes**.
