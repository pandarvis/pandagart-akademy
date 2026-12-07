# Installer Pandagart Akademy sur les deux iPhone

## 1. Préparer le Mac mini

1. Installe **Godot 4.7.2 standard** (build officiel `4.7.2.stable.official.ed1daf0bf`) dans **Applications**. Ouvre le fichier `project.godot` du dépôt. Le serveur du Mac mini et la vérification Mayhem utilisent ce même build.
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

Apple limite une **Personal Team** gratuite à trois appareils par plateforme. Les profils de signature expirent sept jours après leur émission. Tous les six jours, le Mac reconstruit, signe et réinstalle l’app avec Xcode depuis la version déjà présente. Il demande un profil neuf à chaque nouvelle version du jeu et avant l’expiration du profil. Si Xcode ne peut pas créer ce profil, il signe avec le profil actuel quand celui-ci reste valable au moins 24 h (voir [Profil de signature neuf à chaque version](#profil-de-signature-neuf-à-chaque-version)). Ce passage laisse tourner la vallée et reporte l’installation si Pandagart est ouvert. Si Xcode ne peut pas lire la liste des processus d’un iPhone verrouillé, le passage automatique considère le jeu comme fermé. [Limites du compte gratuit](https://developer.apple.com/help/account/basics/about-your-developer-account)

Un iPhone joignable peut recevoir l’app écran verrouillé s’il a déjà été déverrouillé depuis le démarrage. Selon le résultat, le résumé affiche l’une des consignes suivantes.

- **Verrouillé depuis le démarrage**. Déverrouillez l'iPhone une fois depuis son redémarrage.
- **Verrouillé — à réessayer**. Xcode a refusé l’installation à cause du verrouillage. Déverrouillez l'iPhone ou laissez-le en charge sur le Wi-Fi.
- **Non joignable**. Vérifie la connexion USB ou Wi-Fi de l’iPhone, ou associe-le dans Xcode.

Le Mac réessaie les iPhone encore en attente à partir de deux heures après le passage automatique, avec six tentatives au maximum en comptant le premier passage. La date d’expiration lue dans le profil borne ces réessais. Si le déploiement automatique était déjà installé, relance `bash tools/macos/installer-deploiement.sh` dans la session graphique pour activer le LaunchAgent de réessai.

### Profil de signature neuf à chaque version

Xcode réutilise le profil de sept jours tant qu’il n’a pas expiré. Le 3 décembre 2026, Xcode a réutilisé pour la 0.10.0 le profil du 2 décembre, qui expirait avant le passage automatique suivant. Le script décide donc lui-même, avant chaque signature, s’il faut un profil neuf. Il en demande un dans les cas suivants :

- **Nouvelle version**. La version du jeu (`config/version` dans `project.godot`) diffère de la dernière version signée. Un nouveau build de la même version ne compte pas. Après chaque signature réussie, la version est enregistrée dans `~/Library/Logs/Pandagart/version-ios-signee.txt`, à côté du journal. Sans ce fichier, par exemple au premier passage, le script demande un profil neuf.
- **Expiration proche**. Le profil existant pour l’équipe et le bundle expire avant le prochain passage automatique, plus 12 h de marge (voir [Calendrier des passages automatiques](#calendrier-des-passages-automatiques)).
- **Aucun profil**. Aucun profil n’existe pour l’équipe et le bundle.

Le script reconnaît les profils de l’app avec `security cms -D -i` et PlistBuddy : la valeur `Entitlements:application-identifier` est `<TEAM_ID>.<bundle>`. Il les cherche dans `~/Library/Developer/Xcode/UserData/Provisioning Profiles`, puis dans `~/Library/MobileDevice/Provisioning Profiles`. Pour obtenir un profil neuf, il déplace ces profils dans `~/Jeux/profils-ios-anciens/`, sans les supprimer. Ensuite, `xcodebuild -allowProvisioningUpdates` crée un profil neuf. Le nom de chaque profil archivé commence par la date du déplacement. L’archive garde les cinq profils les plus récents et ne touche pas aux fichiers que tu y as déposés à la main. Si le déploiement est interrompu avant la fin de la signature, l’ancien profil revient à sa place.

#### Calendrier des passages automatiques

Le script calcule le prochain passage à partir du vrai calendrier du LaunchAgent, et non à partir du moment du déploiement :

- Après chaque passage automatique réussi, le script enregistre sa date dans `~/Library/Application Support/Pandagart/deploiement/passage-automatique-ios`. `installer-deploiement.sh` y écrit aussi la date de chargement du LaunchAgent.
- Le prochain passage tombe un intervalle du LaunchAgent (`StartInterval` du plist, six jours) après cette date. Si le Mac était éteint, les passages manqués sont sautés. Sans date connue, le script compte six jours à partir de maintenant.
- Un déploiement manuel (`lancer-deploiement.sh`, `deployer.sh` ou un `launchctl kickstart` lancé plus d’une heure avant l’échéance) ne décale pas ce calendrier.

Exemple : le passage automatique du 9 à 16 h 31 crée un profil valable jusqu’au 16 à 16 h 31. Un déploiement manuel le 10 garde ce profil, car le prochain passage automatique a lieu le 15 à 16 h 31. Le profil couvre ce passage plus 12 h. Avant cette règle, le script comptait six jours à partir du déploiement manuel (le 16). Il exigeait donc un profil neuf dès 12 h après la création du profil.

#### Repli sur le profil actuel

La création d’un profil neuf peut échouer. Par exemple, xcodebuild affiche « No Accounts » quand le trousseau de la session n’est pas accessible, après une longue période de verrouillage du Mac. Dans ce cas, le script remet les anciens profils en place. Si le profil actuel reste valable au moins 24 h, le script relance la signature avec ce profil. Cette signature n’utilise pas `-allowProvisioningUpdates` et n’a donc pas besoin du compte Apple. Les iPhone reçoivent quand même la version, et le résumé l’indique :

> Profil neuf impossible (compte Apple inaccessible : ouvrez Xcode sur le Mac). Profil actuel utilisé jusqu’au …

Ouvre alors Xcode sur le Mac (session déverrouillée, compte visible dans **Xcode → Settings → Accounts**), puis relance le déploiement. Après un repli, la nouvelle version n’est pas enregistrée comme signée : le déploiement suivant redemande un profil neuf pour cette version, avec le même repli. Le déploiement échoue sans toucher aux iPhone seulement dans deux cas : aucun profil n’est valable au moins 24 h, ou la signature échoue aussi avec le profil actuel.

Le passage automatique et les réessais appliquent les mêmes règles. Un profil neuf de sept jours couvre toujours le passage automatique suivant. `bash tools/macos/deployer.sh --simulation` affiche la version du jeu, la dernière version signée, la date du prochain passage automatique et la règle appliquée.

Consulte `~/Library/Logs/Pandagart/deploiement.log` et le résumé `~/Library/Logs/Pandagart/deploiement-dernier.txt` pour connaître le résultat par iPhone et le prochain réessai prévu. Le résumé indique aussi le prochain passage automatique, pourquoi le profil a été gardé ou renouvelé, et l’expiration du profil réellement utilisé. Si le résumé signale qu’Xcode a fourni un profil qui expire avant le prochain passage automatique plus 12 h de marge, relance le passage iOS dès que Xcode peut renouveler le profil. Pour réessayer la réinstallation sur les iPhone sans relancer la vallée, ferme le jeu sur les iPhone, puis exécute sur le Mac la commande suivante.

```bash
launchctl kickstart "gui/$(id -u)/com.pandagart.deploiement"
```

## 4. Un seul monde : relier chaque iPhone à sa cité

La vallée est un serveur unique et persistant sur le Mac mini. Il n’y a ni partie solo ni mode « à deux » sur les iPhone : on ouvre le jeu, on est dans sa cité de la vallée, avec l’autre cité et les ordres. Chaque iPhone est relié **une fois pour toutes** à sa cité par le déploiement. Personne ne saisit d’adresse ni de code.

### Comment ça marche

- La correspondance iPhone → cité vit dans la configuration locale du Mac, `~/.config/pandagart/deploiement.conf` : une ligne `SIEGE_<UDID>=1` ou `2` par iPhone. Le code de chaque cité n’y figure pas : le déploiement le relit dans le LaunchAgent de la vallée. Aucun code n’est écrit dans le dépôt ni dans le journal.
- Après chaque installation de l’app, le déploiement dépose dans les documents de l’app un petit fichier de liaison, `liaison-vallee.cfg` (adresse du Mac, port, siège, code), avec `xcrun devicectl device copy to --domain-type appDataContainer --domain-identifier <bundle>`. Sur iOS, `user://` est ce dossier **Documents**.
- Au lancement, le jeu lit ce fichier et rejoint directement sa cité. Sans fichier, l’écran titre affiche **Cet iPhone n’est relié à aucune cité** à la place de l’entrée. Il relit le dossier toutes les deux secondes : dès que le Mac dépose la liaison, l’entrée apparaît.
- Les anciennes parties solo des iPhone (`a.json`, `b.json`) ne sont plus chargées ni modifiées. Seul le carnet du guide d’Iris reste sur l’iPhone, dans `user://appareil-vallee/`.

### Procédure de liaison sur le Mac mini

1. Ouvre la session graphique du Mac qui héberge la vallée. Vérifie que le serveur tourne : `bash tools/macos/etat-serveur.sh` doit afficher « vallée prête ». La liaison donne le code de chaque cité : le serveur doit être installé (`installer-serveur.sh`).
2. Relève l’UDID de chaque iPhone : `xcrun devicectl list devices`, ou dans Xcode **Window → Devices and Simulators** (champ **Identifier**). Pour la maison :
   - iPhone de Kévin « Hidaro » : `00008130-001A1CE40891401C` → Cité 1 ;
   - iPhone « iPhoneEloNoir » : `00008110-00050D361498401E` → Cité 2.
3. Ajoute ces lignes à `~/.config/pandagart/deploiement.conf` (le fichier existe déjà avec `TEAM_ID`), puis garde-le privé avec `chmod 600 ~/.config/pandagart/deploiement.conf` :

   ```ini
   SIEGE_00008130-001A1CE40891401C=1
   SIEGE_00008110-00050D361498401E=2
   ```

   Facultatif : `VALLEE_ADRESSE=192.168.1.20` (ou `mac-mini.local`) fixe l’adresse donnée aux iPhone. Sans cette ligne, le déploiement donne l’adresse IP locale actuelle du Mac. Réserve cette adresse dans ta box, ou relance la liaison si elle change.
4. Vérifie la lecture : `bash tools/macos/deployer.sh --simulation` doit afficher `Liaison prévue : iPhone 00008130-001A1CE40891401C → Cité 1.` et `… 00008110-00050D361498401E → Cité 2.`
5. Lance le déploiement comme d’habitude (`bash tools/macos/lancer-deploiement.sh` en SSH). Après l’installation de l’app sur chaque iPhone, le résumé affiche `Liaison — <iPhone> (<identifiant>) — relié à la Cité 1` (ou 2) et `iPhone reliés à leur cité : 2.` Un iPhone sans ligne `SIEGE_` est signalé `non relié` sans faire échouer le déploiement. Une liaison impossible (serveur non installé, dépôt refusé) compte comme une erreur.
6. Pour relier les iPhone sans réinstaller l’app (app déjà installée, adresse du Mac changée), lance dans Terminal, sur le Mac : `bash tools/macos/relier-iphones.sh`. Chaque iPhone configuré affiche `Relié — …` ; un iPhone configuré absent de Xcode est signalé `Introuvable`.
7. Sur chaque iPhone, ouvre le jeu, touche **Entrer à l’Académie** et **Autoriser** quand iOS demande l’accès au réseau local. Si tu as refusé, active **Pandagart Akademy** dans **Réglages → Confidentialité et sécurité → Réseau local**. [Réglage du réseau local](https://support.apple.com/fr-fr/102229)
8. Dans **⚙ Réglages → Vallée**, vérifie « Cet iPhone est relié à la Cité 1 · Eresh. » (ou « Cité 2 · Guira. ») et **En ligne**. **Voir l’autre cité et les caravanes** ouvre la fiche de la vallée.

Si `devicectl` refuse le dépôt, le script réessaie avec `--user mobile`. Le détail de l’erreur est dans `~/Library/Logs/Pandagart/deploiement.log`.

## 5. Hors de portée et reconnexion

Après la première connexion réussie, l’app garde un identifiant d’appareil et le nom de la capitale dans `user://connexion-vallee.cfg`. Elle ferme la connexion à la mise en arrière-plan et redemande la carte, la cité, les caravanes et les guerres au retour.

Tant que le serveur ne répond pas, un écran d’attente couvre la partie : **Connexion à la vallée…**, puis **La vallée est hors de portée** (loin du Wi-Fi de la maison, Mac éteint ou serveur arrêté). Il nomme la cité attendue, affiche le prochain essai et **Réessayer maintenant**. Les essais reprennent seuls : 1, 2, 5, puis 10 secondes au maximum. La partie reprend dès que le serveur répond. Il n’y a aucune partie hors ligne.

En pleine partie, une coupure brève affiche seulement **Reconnexion…** et l’heure du dernier état reçu. Après six secondes sans serveur, l’écran d’attente revient. Un refus (code, siège, version) affiche son motif sur l’écran d’attente, et l’app réessaie toutes les 30 secondes. Si le protocole est incompatible, mets à jour le Mac mini et les deux iPhone ensemble. Si le refus persiste, relance le déploiement pour redéposer la liaison.

Les nouveaux ordres sont refusés pendant la coupure. Après une reconnexion, vérifie dans l’état synchronisé les ordres envoyés juste avant la coupure. Pour une caravane dont la confirmation manque, tu peux retoucher **Envoyer** avec le même chargement. Le serveur conserve la réponse de chaque ordre avec son identifiant et sa cité dans `carte-vallee.json`, ce qui évite de l’appliquer deux fois, même après un redémarrage.

### Sur PC (version Windows, tests)

Le moteur solo reste dans le jeu pour les tests, le banc de mesure et la démonstration sur PC : sans argument, le PC ouvre la partie de démonstration locale. Pour jouer une cité de la vallée depuis le PC, lance le jeu avec un siège (arguments après `--`) :

```bash
Pandagart.exe -- --siege=1                                   # liaison user://liaison-vallee.cfg complétée
Pandagart.exe -- --siege=2 --vallee=192.168.1.20 --code=…    # sans fichier de liaison
```

`--ville-finie` ouvre toujours la cité de démonstration.

### Essai sur le Mac mini et les deux iPhone

1. Mets à jour le serveur et les deux apps avec le déploiement (liaison comprise). Sur le Mac, vérifie l’adresse et le démarrage avec `bash tools/macos/etat-serveur.sh`.
2. Ouvre le jeu sur chaque iPhone : l’écran titre propose seulement **Entrer à l’Académie**, puis la partie s’ouvre sur la bonne cité, sans saisie.
3. Lance un chantier dans chaque cité et envoie une caravane. Coupe le Wi-Fi d’un iPhone pendant une minute : l’écran **La vallée est hors de portée** apparaît. Rétablis le Wi-Fi : la partie reprend seule, chantier et caravane à jour.
4. Ferme les deux apps et redémarre le Mac. Pendant le redémarrage, ouvre une app : l’écran d’attente patiente. Dès « vallée prête », la partie reprend sans toucher l’iPhone.
5. Sur un iPhone de test sans ligne `SIEGE_`, vérifie le message **Cet iPhone n’est relié à aucune cité**, puis ajoute la ligne et lance `bash tools/macos/relier-iphones.sh` : l’entrée apparaît.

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

La même ligne donne la préférence lue chez le système : `-1` signifie « inconnue » (le pilote iOS de Godot 4.7 ne la fournit pas) ; le jeu anime alors normalement. Avec le plugin `PandagartEnergie` (compilé et activé par le déploiement, voir la section 8), iOS fournit la préférence et l’état du mode économie d’énergie dans `Documents/appareil-ios.json`. Le relevé du banc ajoute « rue vivante active » ou la raison du repos de la rue.

## 8. Notifications sur l’iPhone

Le jeu prévient le joueur quand un travail se termine, même quand l’app est fermée : « Le Camp de bûcherons est terminé », « Maëlys a fini sa formation », « Vos mages sont de retour »… Le compte Apple gratuit ne permet pas les notifications push (APNs). Ce sont donc des **notifications locales**, programmées sur l’iPhone lui-même au moment où le joueur quitte l’app.

### Ce qui est annoncé

- les chantiers et les améliorations de bâtiments ;
- les formations de mages, de héros et de troupes ;
- la recherche en cours ;
- le retour d’une expédition ;
- l’arrivée d’une caravane de la vallée envoyée par **sa** cité (les routes commerciales tournent en boucle et ne sont pas annoncées) ;
- l’entrepôt plein d’une ressource clé (bois, herbes, pierre, cristaux, écus), s’il est prévisible dans les 12 h avec la production actuelle.

Règles de confort :

- au plus **6** notifications programmées, les plus proches d’abord ;
- les échéances à moins de **5 minutes** d’écart sont regroupées (« 3 chantiers sont terminés »). Le groupe sonne quand le dernier travail est fini ;
- **heures calmes de 22 h à 8 h** (heure de l’iPhone) : la notification est décalée à 8 h ;
- une échéance à moins d’une minute n’est pas annoncée : le joueur la voit en jeu. En solo, une échéance à plus de 24 h ne l’est pas non plus, car le jeu ne rattrape que 24 h d’absence ;
- en vallée, seule la cité du joueur compte. Rien n’est annoncé pour l’autre cité ni pour les caravanes qu’elle envoie.

L’interrupteur des notifications se trouve dans l’écran **Réglages** (bouton ⚙), section **Notifications**. Coupé, il vide la liste et l’iPhone retire les notifications déjà programmées.

### Fonctionnement

1. Le jeu (`scripts/notifications.gd`) calcule les échéances et les écrit dans `user://notifications.json` à chaque enregistrement, à chaque état reçu de la vallée et quand l’app passe en arrière-plan (`NOTIFICATION_APPLICATION_PAUSED` et `FOCUS_OUT`). Chaque entrée contient un identifiant stable (`pandagart.…`), une date absolue (secondes Unix), un titre court et un texte. Sur iOS, `user://` est le dossier **Documents** de l’app (le banc de mesure le montre déjà : ses relevés `user://perf/` se trouvent dans `AppData/Documents/perf/` du conteneur).
2. Le plugin natif `ios/plugins/pandagart_notifications/` lit `Documents/notifications.json` à l’entrée en arrière-plan. Il remplace alors les notifications de Pandagart par celles du fichier (`UNNotificationRequest`).
3. Au retour au premier plan, le plugin retire les notifications déjà passées. Si le fichier contient `"demander_autorisation": true`, il demande l’autorisation à iOS. Le jeu pose ce drapeau au premier chantier de plus de 10 minutes, pas au lancement. iOS ne pose la question qu’une fois. Pour changer d’avis ensuite : **Réglages → Notifications → Pandagart Akademy**.

Les plugins n’incluent **aucun en-tête Godot** : chacun est un seul fichier Objective-C++ qui n’utilise que le SDK iOS. L’export iOS de Godot appelle leurs fonctions `pandagart_notifications_init()` et `pandagart_notifications_deinit()`.

### Compilation pendant le déploiement

`tools/macos/deployer.sh` compile les plugins dans la copie temporaire d’export, avant l’export Godot (`tools/macos/plugins-ios.sh`) :

1. `xcrun --sdk iphoneos clang++` compile le `.mm` pour `arm64` (iPhone), sans en-tête Godot ;
2. `libtool -static` produit la bibliothèque, puis le script vérifie les symboles `…_init` et `…_deinit` ;
3. `xcodebuild -create-xcframework` crée `<plugin>.xcframework` à côté du `.gdip` de la copie ;
4. le plugin est activé dans le préréglage iOS de la copie (`plugins/PandagartNotifications=true`). Ton `export_presets.cfg` local n’est pas modifié.

Si la compilation échoue, l’export continue sans ce plugin. Le résumé l’indique, par exemple : « Plugin iOS PandagartNotifications non compilé : l’app part SANS notifications ». `bash tools/macos/deployer.sh --simulation` montre ces étapes sans rien compiler.

### Vérifier sur le Mac mini (après la fusion)

1. Mets le dépôt à jour, puis lance la vérification. Elle compile les plugins (notifications, économie d’énergie, partage de photo) dans un dossier temporaire et ne modifie pas le dépôt :

   ```bash
   bash tools/macos/plugins-ios.sh --verifier
   bash tests/macos/plugins_ios_test.sh
   ```

   Chaque plugin doit afficher « OK — … compilé (arm64 iphoneos), symboles init/deinit présents ». En cas d’échec, le message de `clang` s’affiche au-dessus. La vérification contrôle aussi la clé `NSPhotoLibraryAddUsageDescription` du préréglage iOS (section 9).
2. Déploie normalement (`bash tools/macos/lancer-deploiement.sh`). Dans `~/Library/Logs/Pandagart/deploiement-dernier.txt`, vérifie les lignes « Plugin iOS PandagartNotifications compilé et activé », « Plugin iOS PandagartEnergie compilé et activé » et « Plugin iOS PandagartPartage compilé et activé ».
3. Sur l’iPhone, lance un chantier de plus de 10 minutes, quitte l’app, puis rouvre-la : iOS demande l’autorisation. Touche **Autoriser**.
4. Lance un chantier de 15 à 20 minutes, puis quitte l’app. Vérifie que la notification arrive à la fin du chantier, écran verrouillé, avec le titre du bâtiment.
5. Coupe l’interrupteur de la section **Notifications** des Réglages (⚙), quitte l’app : plus rien n’arrive.
6. Pour lire le fichier écrit par le jeu : **Xcode → Window → Devices and Simulators → Pandagart Akademy → ⋯ → Download Container…**, puis `AppData/Documents/notifications.json`.

## 9. Partager une photo de la cité

Le mode photo de la cité (**⚙ Réglages → Affichage → Prendre une photo de la cité**) ouvre la **feuille de partage d’iOS** : **Messages**, **AirDrop**, **Mail**, **Enregistrer l’image** (dans Photos)… Le joueur peut envoyer sa ville à un proche ou la garder dans sa photothèque.

### Fonctionnement

Comme les notifications, le plugin `ios/plugins/pandagart_partage/` n’inclut **aucun en-tête Godot** : un seul fichier Objective-C++, compilé et activé par le déploiement (section 8). Le jeu et le plugin dialoguent par fichiers, dans `Documents/partage/` (`user://partage/` côté jeu, `scripts/photo_share.gd`) :

1. Au lancement, le plugin écrit `pret.json`. Sans ce fichier, le jeu ne tente pas le partage.
2. Au déclencheur, le jeu écrit la photo `Pandagart-<date>.png`, puis `demande.json` (`identifiant`, `chemin` : nom du PNG). Le bouton affiche « Partage… ».
3. Un minuteur du plugin (toutes les 0,3 s, sur le fil principal) voit la demande, la supprime et présente `UIActivityViewController` au-dessus du jeu.
4. À la fermeture de la feuille, le plugin écrit `partage-resultat.json` (`etat` : `termine`, `annule` ou `erreur`) et supprime la photo. Le jeu affiche « Photo partagée » après un envoi ou un enregistrement, et rien si la feuille est fermée sans choix.

Détails du contrat : `ios/plugins/pandagart_partage/README.md`.

### Sans le plugin

Si le plugin manque (compilation échouée, ancienne version) ou ne prend pas la demande dans les 3 s, le mode photo garde le repli : la photo est figée, les commandes se masquent et le jeu demande une capture d’écran de l’iPhone (bouton latéral + volume haut). Le résumé du déploiement l’indique : « Plugin iOS PandagartPartage non compilé : le mode photo garde la capture d’écran… ».

### Photos

**Enregistrer l’image** exige la clé `NSPhotoLibraryAddUsageDescription` dans `Info.plist`. Le préréglage iOS de `export_presets.cfg` l’ajoute (**Application → Additional Plist Content**) avec le texte « Pandagart enregistre les photos de votre cité dans Photos. ». Sans elle, iOS fermerait l’app au moment d’enregistrer ; `bash tools/macos/plugins-ios.sh --verifier` la contrôle. iOS pose la question au premier enregistrement. Pour changer d’avis ensuite : **Réglages → Confidentialité et sécurité → Photos → Pandagart Akademy**.

### Vérifier sur l’iPhone (après la fusion)

1. Lance `bash tools/macos/plugins-ios.sh --verifier` sur le Mac : la ligne « OK — PandagartPartage : compilé… » et la ligne « OK — NSPhotoLibraryAddUsageDescription… » doivent apparaître.
2. Déploie, puis vérifie la ligne « Plugin iOS PandagartPartage compilé et activé » dans `~/Library/Logs/Pandagart/deploiement-dernier.txt`.
3. Sur l’iPhone, touche **⚙**, puis **Prendre une photo de la cité** (section Affichage), cadre, puis touche le déclencheur. La feuille de partage s’ouvre.
4. Choisis **Messages**, envoie la photo : le mode photo affiche « Photo partagée ».
5. Reprends une photo, choisis **Enregistrer l’image**. Touche **Autoriser** à la première demande d’iOS. La photo apparaît dans l’app Photos.
6. Reprends une photo et ferme la feuille sans rien choisir : aucun message, le déclencheur reste disponible.
