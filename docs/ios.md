# Installer Pandagart Akademy sur les deux iPhone

## 1. Préparer le Mac mini

1. Installe **Godot 4.7.2 standard** (édition GDScript) dans **Applications**. Ouvre le fichier `project.godot` du dépôt.
2. Dans Godot, ouvre **Éditeur → Gérer les modèles d’exportation**. Télécharge et installe les modèles **4.7.2.stable** de l’édition standard. Ce paquet contient les modèles iOS de développement et de production (`ios.zip`).
3. Installe **Xcode** avec la prise en charge d’iOS. Lance-le une première fois pour accepter la licence et installer les composants demandés. Dans **Xcode → Settings → Accounts**, ajoute ton compte Apple. [Guide iOS de Godot](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_ios.html)

Le compte gratuit suffit pour installer l’app directement depuis Xcode sur les deux iPhone. Xcode affiche **Personal Team**. Apple autorise jusqu’à trois appareils, et les profils expirent au bout de sept jours. Il faut alors reconstruire et réinstaller l’app sur chaque téléphone. [Limites du compte gratuit](https://developer.apple.com/help/account/basics/about-your-developer-account)

L’abonnement annuel **Apple Developer Program** permet aussi l’installation directe. Il autorise jusqu’à 100 iPhone enregistrés par année d’abonnement. Il donne accès à TestFlight et à l’App Store. Pour une installation directe, pense à renouveler les profils de signature à leur expiration. [Limites des appareils enregistrés](https://developer.apple.com/help/account/devices/devices-overview)

## 2. Exporter le projet Xcode

1. Dans Godot, ouvre **Projet → Exporter** et sélectionne **iOS**. Dans **Application → App Store Team ID**, saisis le code de dix caractères de ton équipe Apple. Avec un compte payant, tu peux le trouver dans les détails de ton abonnement sur le site Apple Developer. Avec une **Personal Team**, tu peux créer un petit projet iOS temporaire dans Xcode, choisir ton équipe dans **Signing & Capabilities**, puis lire la valeur `DEVELOPMENT_TEAM` dans le fichier `project.pbxproj` de ce projet.
2. Garde `com.pandagart.akademy` comme **Bundle Identifier**. Si Xcode indique qu’il est déjà pris, choisis un identifiant unique dans le préréglage Godot, puis réexporte. Utilise le même identifiant pour les deux téléphones.
3. Laisse les champs de profil de signature vides pour que Xcode les gère. L’option **Export Project Only** est déjà activée. Clique sur **Exporter le projet** et choisis `build/ios/Pandagart.xcodeproj` dans un dossier `build/ios` vide. Ouvre ensuite ce fichier dans Xcode. [Export vers Xcode](https://docs.godotengine.org/en/stable/tutorials/export/exporting_for_ios.html)

Le préréglage cible l’iPhone en portrait et ajoute le message d’autorisation dans `Info.plist`. Le jeu contacte directement l’adresse du Mac en ENet sur UDP 24422. Ce transport utilise l’autorisation réseau local d’iOS et ne demande pas d’exception ATS. [Réseau local](https://developer.apple.com/documentation/technotes/tn3179-understanding-local-network-privacy) · [App Transport Security](https://developer.apple.com/documentation/security/preventing-insecure-network-connections)

## 3. Signer et installer sur chaque iPhone

1. Dans Xcode, sélectionne la cible **Pandagart**, ouvre **Signing & Capabilities** et coche **Automatically manage signing**. Dans **Team**, sélectionne l’équipe saisie dans Godot.
2. Branche le premier iPhone au Mac, déverrouille-le et accepte **Faire confiance** si demandé. Si Xcode demande d’activer le mode développeur, ouvre **Réglages → Confidentialité et sécurité → Mode développeur** sur l’iPhone et suis les instructions de redémarrage. [Mode développeur sur iPhone](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device)
3. Choisis l’iPhone comme destination en haut de Xcode et clique sur **Run** (▶). Attends que l’app s’ouvre. Recommence avec le second iPhone en le sélectionnant comme destination.

## Mettre à jour à distance et garder l'app valide

1. Branche chaque iPhone au Mac une première fois en USB. Déverrouille-le et accepte **Faire confiance**. Dans Xcode, sélectionne l’iPhone dans **Window → Device Hub** (ou **Devices and Simulators** selon la version) et active **Connect via network** si l’option apparaît. Débranche le câble et vérifie que l’iPhone est joignable dans Xcode sur le même Wi-Fi. [Guide Apple des commandes pour appareils](https://developer.apple.com/documentation/xcode/interacting-with-devices-using-the-command-line)
2. Active **Mode développeur** dans **Réglages → Confidentialité et sécurité** sur chaque iPhone, puis confirme après le redémarrage. Installe l’app une première fois avec **Run** dans Xcode pour enregistrer l’appareil auprès de la **Personal Team**. Si iOS demande d’approuver le développeur, ouvre **Réglages → Général → VPN et gestion de l’appareil**, puis approuve ton compte développeur. [Mode développeur sur iPhone](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device)
3. Crée `~/.config/pandagart/deploiement.conf` sur le Mac avec l’identifiant d’équipe de dix caractères relevé dans Xcode. Garde le fichier privé avec `chmod 600 ~/.config/pandagart/deploiement.conf`. Ajoute `BUNDLE_ID` seulement si tu as choisi un identifiant différent. Utilise celui qui a servi à la première installation pour conserver les données de l’app sur les deux iPhone.

   ```ini
   TEAM_ID=XXXXXXXXXX
   BUNDLE_ID=com.pandagart.akademy
   ```

   Le script injecte l’identifiant d’équipe dans une copie temporaire utilisée pour l’export. Si tu as saisi l’identifiant dans Godot pour le premier essai, garde cette modification de `export_presets.cfg` hors de l’index Git.

4. Depuis la session graphique du Mac, installe le LaunchAgent avec `bash tools/macos/installer-deploiement.sh`. Utilise ensuite `bash tools/macos/lancer-deploiement.sh` en SSH pour mettre à jour le jeu, la vallée et les iPhone. Tu peux examiner les étapes avec `bash tools/macos/deployer.sh --simulation`. [Commande à distance et journaux](serveur-mac.md#mettre-à-jour-à-distance-et-garder-lapp-valide)

Apple limite une **Personal Team** gratuite à trois appareils par plateforme. Les profils de signature expirent sept jours après leur émission. Tous les six jours, le Mac reconstruit, signe et réinstalle l’app avec Xcode depuis la version déjà présente. Il demande un profil neuf à chaque nouvelle version du jeu et avant l’expiration du profil (voir [Profil de signature neuf à chaque version](#profil-de-signature-neuf-à-chaque-version)). Ce passage laisse tourner la vallée et reporte l’installation si Pandagart est ouvert. Si Xcode ne peut pas lire la liste des processus d’un iPhone verrouillé, le passage automatique considère le jeu comme fermé. [Limites du compte gratuit](https://developer.apple.com/help/account/basics/about-your-developer-account)

Un iPhone joignable peut recevoir l’app écran verrouillé s’il a déjà été déverrouillé depuis le démarrage. Selon le résultat, le résumé affiche l’une des consignes suivantes.

- **Verrouillé depuis le démarrage**. Déverrouillez l'iPhone une fois depuis son redémarrage.
- **Verrouillé — à réessayer**. Xcode a refusé l’installation à cause du verrouillage. Déverrouillez l'iPhone ou laissez-le en charge sur le Wi-Fi.
- **Non joignable**. Vérifie la connexion USB ou Wi-Fi de l’iPhone, ou associe-le dans Xcode.

Le Mac réessaie les iPhone encore en attente à partir de deux heures après le passage automatique, avec six tentatives au maximum en comptant le premier passage. La date d’expiration lue dans le profil borne ces réessais. Si le déploiement automatique était déjà installé, relance `bash tools/macos/installer-deploiement.sh` dans la session graphique pour activer le LaunchAgent de réessai.

### Profil de signature neuf à chaque version

Xcode réutilise le profil de sept jours tant qu’il n’a pas expiré. Le 3 décembre 2026, Xcode a réutilisé pour la 0.10.0 le profil du 2 décembre, qui expirait avant le passage automatique suivant. Le script décide donc lui-même, avant chaque signature, s’il faut un profil neuf. Il en demande un dans les cas suivants :

- **Nouvelle version**. La version du jeu (`config/version` dans `project.godot`) diffère de la dernière version signée. Un nouveau build de la même version ne compte pas. Après chaque signature réussie, la version est enregistrée dans `~/Library/Logs/Pandagart/version-ios-signee.txt`, à côté du journal. Sans ce fichier, par exemple au premier passage, le script demande un profil neuf.
- **Expiration proche**. Le profil existant pour l’équipe et le bundle expire avant le prochain passage de six jours, plus 12 h de marge.
- **Aucun profil**. Aucun profil n’existe pour l’équipe et le bundle.

Le script reconnaît les profils de l’app avec `security cms -D -i` et PlistBuddy : la valeur `Entitlements:application-identifier` est `<TEAM_ID>.<bundle>`. Il les cherche dans `~/Library/Developer/Xcode/UserData/Provisioning Profiles`, puis dans `~/Library/MobileDevice/Provisioning Profiles`. Pour obtenir un profil neuf, il déplace ces profils dans `~/Jeux/profils-ios-anciens/`, sans les supprimer. Ensuite, `xcodebuild -allowProvisioningUpdates` crée un profil neuf. Le nom de chaque profil archivé commence par la date du déplacement. L’archive garde les cinq profils les plus récents et ne touche pas aux fichiers que tu y as déposés à la main. Si la signature échoue ou si le déploiement est interrompu avant la fin de la signature, l’ancien profil revient à sa place. Le résumé indique alors l’échec, et aucun iPhone n’est mis à jour.

Le passage automatique de six jours et les réessais appliquent la même règle. Un profil neuf de sept jours couvre toujours le passage suivant. `bash tools/macos/deployer.sh --simulation` affiche la version du jeu, la dernière version signée et la règle appliquée.

Consulte `~/Library/Logs/Pandagart/deploiement.log` et le résumé `~/Library/Logs/Pandagart/deploiement-dernier.txt` pour connaître le résultat par iPhone et le prochain réessai prévu. Le résumé indique aussi pourquoi le profil a été gardé ou renouvelé, et l’expiration du profil réellement utilisé. Si le résumé signale qu’Xcode a fourni un profil qui expire avant le prochain passage de six jours plus 12 h de marge, relance le passage iOS dès que Xcode peut renouveler le profil. Pour réessayer la réinstallation sur les iPhone sans relancer la vallée, ferme le jeu sur les iPhone, puis exécute sur le Mac la commande suivante.

```bash
launchctl kickstart "gui/$(id -u)/com.pandagart.deploiement"
```

## 4. Lancer et rejoindre la vallée

1. Connecte le Mac mini et les deux iPhone au réseau de la maison. Installe le serveur et relève l’adresse IP locale affichée par l’installateur ou le script d’état. [Guide du serveur sur le Mac mini](serveur-mac.md)
2. Sur le premier iPhone, ouvre **Territoires → Jouer à deux**, sélectionne **Cité 1 · Pandagart**, saisis l’adresse IP du Mac et le premier code, puis touche **Rejoindre la vallée**. Sur le deuxième iPhone, fais de même avec **Cité 2 · Lunargent** et le second code.
3. Sur chaque iPhone, touche **Autoriser** quand iOS demande l’accès au réseau local. Si la première tentative échoue pendant l’affichage de la demande, l’app réessaie automatiquement. Si tu as refusé, active **Pandagart Akademy** dans **Réglages → Confidentialité et sécurité → Réseau local**, puis reviens dans l’app. [Réglage du réseau local](https://support.apple.com/fr-fr/102229)
4. Dans **Votre vallée**, vérifie que l’autre cité s’affiche en ligne. Sur chaque iPhone, ouvre une fiche et vérifie que les ressources et les onglets restent lisibles sous l’encoche ou la Dynamic Island et au-dessus de la barre d’accueil.

## 5. Reconnexion et changement de vallée

Après la première connexion réussie, l’app conserve l’adresse du Mac, le port, la cité, le code et un identifiant d’appareil dans `user://connexion-vallee.cfg`, dans le conteneur privé de l’app. Garde ce fichier privé, il contient le code de la cité. L’app rejoint la vallée au lancement. Elle ferme la connexion à la mise en arrière-plan et redemande la carte, la cité, les caravanes et les guerres au retour.

Au démarrage, l’écran de reconnexion indique la cité attendue et rappelle que sa partie est enregistrée sur le Mac mini. **Réessayer** relance la connexion, **Corriger la connexion** ouvre les réglages et **Jouer en solo** reprend la partie de l’appareil en gardant les réglages de la vallée. Si le Mac tarde à répondre, vérifie qu’il est éveillé et que Pandagart est autorisé à accéder au réseau local.

Si le Wi-Fi coupe ou si le Mac redémarre en cours de jeu, **Reconnexion…** affiche l’heure du dernier état reçu. Les délais entre les tentatives sont de 1, 2, 5, 10, puis 30 secondes au maximum. **En ligne** revient dès réception d’un nouvel état complet. Un refus affiche son motif. Si le protocole est incompatible, le message indique les versions disponibles. Mets alors à jour le Mac mini et les deux iPhone ensemble.

Pour changer de Mac, de cité ou de code, ou revenir au solo, touche **Territoires → Votre vallée → Changer de vallée / se déconnecter**. Si la vallée n’a pas encore ouvert dans cette session, le bouton se trouve dans **Jouer à deux**. Ouvre ensuite **Jouer à deux** pour saisir les nouveaux réglages.

Les nouveaux ordres sont refusés pendant la coupure. Après une reconnexion, vérifie dans l’état synchronisé les ordres envoyés juste avant la coupure. Pour une caravane dont la confirmation manque, tu peux retoucher **Envoyer** avec le même chargement. Le serveur conserve la réponse de chaque ordre avec son identifiant et sa cité dans `carte-vallee.json`, ce qui évite de l’appliquer deux fois, même après un redémarrage.

### Essai sur le Mac mini et les deux iPhone

1. Mets à jour le serveur et les deux apps, puis rejoins la vallée une fois par iPhone avec les deux cités distinctes. Sur le Mac, vérifie l’adresse et le démarrage avec `bash tools/macos/etat-serveur.sh`.
2. Lance un chantier dans chaque cité et envoie une caravane. Verrouille un iPhone et coupe le Wi-Fi de l’autre pendant une minute. Rétablis le Wi-Fi et reviens dans les apps. Vérifie que **En ligne** revient avec une heure actualisée et que le chantier et la caravane avancent ou sont terminés.
3. Ferme les deux apps et redémarre le Mac. Ouvre la session macOS qui héberge le serveur si nécessaire, puis vérifie « vallée prête » avec le script d’état. Rouvre les deux apps. Vérifie que chaque iPhone retrouve sa cité sans ressaisie, avec ses chantiers et ses caravanes ou leurs résultats s’ils se sont terminés entre-temps.
4. Sur un iPhone, utilise **Changer de vallée / se déconnecter**, puis relance l’app pour vérifier le retour au solo. Essaie un mauvais code, vérifie le motif et l’absence de nouveaux essais, puis saisis le bon code.

### Dépannage avec un lancement manuel

Si le LaunchAgent est installé, utilise d’abord le script de désinstallation pour libérer le port UDP 24422. Ouvre un terminal dans le dossier contenant `project.godot` et remplace les exemples par tes deux codes distincts d’au moins six caractères.

```bash
export PANDAGART_CITE_1='ton-premier-code'
export PANDAGART_CITE_2='ton-second-code'
/Applications/Godot.app/Contents/MacOS/Godot --headless --path . -- --serve
```

Quand le terminal affiche « vallée prête », laisse-le ouvert. Tu peux retrouver l’adresse IP du Mac dans **Réglages Système → Réseau**. Après le dépannage, arrête le serveur manuel avec **Ctrl+C** et relance l’installateur pour rétablir le démarrage automatique.

## 6. Mesurer la fluidité de la cité

Le banc de mesure est intégré au jeu. Il pose sa propre cité de démonstration au rang V et ne lit ni ne modifie ta partie.

1. Installe la version à mesurer, ouvre l’app et laisse-la tourner une minute pour qu’elle chauffe.
2. Touche le bouton **⚙** en haut à droite, fais défiler l’écran **Réglages** jusqu’à **À propos** et touche cinq fois de suite, en moins de quatre secondes, la ligne **Version …**.
3. Pose l’iPhone et n’y touche plus pendant environ 25 secondes. Le banc enchaîne seul la vue fixe au niveau V, le glissement continu, le pincement, l’ouverture d’un anneau et la livraison d’un chantier.
4. Le relevé s’affiche ensuite : moyenne, P95 et pire image de chaque scénario, temps CPU et GPU de rendu, appels de rendu, mémoire statique et vidéo, pic de reconstruction et premier affichage de la cité. Fais une capture d’écran (bouton latéral + volume haut), puis touche **Fermer le banc**.
5. Le relevé est aussi enregistré dans le dossier `perf` des données de l’app (`banc-<date>.json` et `.txt`). Pour le récupérer depuis le Mac : dans Xcode, ouvre **Window → Devices and Simulators**, choisis l’iPhone, puis **Pandagart Akademy → ⋯ → Download Container…**. Les fichiers sont dans `AppData/Documents/perf/` du paquet téléchargé.

Pour comparer deux versions, refais la mesure dans les mêmes conditions : batterie au-dessus de 50 %, mode économie d’énergie coupé, luminosité identique. Sur PC, le même banc se lance avec `tools/city_bench.gd` (voir `docs/ville-v2/lot-6/README.md`).

## 7. La cité ne s’anime pas

La ligne **Animations : …** de la section **Affichage** des **Réglages** (bouton ⚙) (et en tête du relevé du banc) dit pourquoi :

- **actives** : passants, métiers, cultures, inertie et transitions tournent normalement ;
- **réduites (système)** : iOS demande moins d’animations (**Réglages → Accessibilité → Mouvement → Réduire les animations**) ;
- **réduites (jeu)** : le jeu lui-même demande moins d’animations (interrupteur « Réduire les animations » des Réglages, mémorisé dans `affichage.cfg` à côté de la sauvegarde, ou lancement avec `-- --reduce-motion`) ;
- **économie d’énergie** : le mode économie d’énergie d’iOS met seulement la rue de la cité au repos.

La même ligne donne la préférence lue chez le système : `-1` signifie « inconnue » (le pilote iOS de Godot 4.7 ne la fournit pas) ; le jeu anime alors normalement. Le relevé du banc ajoute « rue vivante active » ou la raison du repos de la rue.
