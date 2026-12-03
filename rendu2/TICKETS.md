# Deuxième passe · lots prêts à intégrer

Base des comparaisons et parent du prototype : `85906dc`. Les estimations portent sur la reprise du code existant, la revue et la recette sur appareil. Les fichiers d’import et UID suivent leur source. Les lots possèdent des fichiers distincts. La ligne R est le raccord commun des deux lots 3D.

| Priorité | Lot | Effet pour le joueur | Effort estimé |
|---:|---|---|---|
| 1 | F · Fête et ciel, avec R | Le nouvel âge donne un spectacle de quelques secondes et modifie le ciel de la veillée | 2 jours + ½ jour de raccord |
| 2 | T · Invitation et portail | Le premier toucher ouvre les portes sur sa propre fondation | ½ à 1 jour |
| 3 | H · Habitants et météo, avec R | Les métiers, les élèves et les compagnons se lisent à chaque visite | 1 à 2 jours |
| 4 | G · Gravures et matières de gestion | Trois activités reconnaissables dès l’arrivée, des documents cohérents dans les huit vues | 1 jour |
| 5 | C · Commerce et réserves | Le chariot et le stock montrent où en est un ordre, avec les quantités exactes | ½ à 1 jour |
| 6 | I · Influence | Le dernier délai se repère sur la case et se lit dans la fiche | ½ jour |
| Livraison | Q · Preuves et iPhone 13 | Cadrages, performance, gestes, audio et accessibilité | 1 jour de recette |

**Départ conseillé.** Lancer F et T ensemble. R branche la fête à la cité. H peut développer ses maillages en parallèle, G son langage de feuillets. C et I consomment les composants visuels de G. Les actions du moteur et les dates calculées par la simulation font foi pour tous les lots.

### F · Pavoiser le Bourg et allumer son ciel

**Fichiers.** `assets/ville/ciel.gdshader`, `scripts/city_climate.gd`, `scripts/city_festival.gd`, `scripts/city_fireflies.gdshader`, `scripts/city_fireworks.gdshader`, `scripts/audio/audio_director.gd`, `assets/audio/effets/carillon.wav`, `tools/generate_audio.mjs`, `tests/nuits_fete_capture.gd`.

**Travail.** Préparer le pavoisement, les gerbes du soir, les lucioles estivales et le carillon. Conserver la date de veillée par fondation dans les préférences de présentation. Le même soir, l’aurore revient au-dessus du parvis après relance. Les constellations gardent un cap fixe. Brancher en R le changement d’âge confirmé et les commandes de regard.

**Recette.** En juillet, monter l’Académie au rang III par l’ordre du jeu. Contrôler cloches, étendards, ruban du Bourg et gerbes. Revenir le même soir, le lendemain et depuis une seconde fondation. Vérifier la lisibilité à midi ainsi qu’en mouvement réduit, en économie d’énergie et son coupé. Rejouer le test audio avec ses seuils de sonie. [Fête](apres/fete-age.gif) · [Aurore](apres/aurore.gif) · [Recette complète](NUITS-FETE.md)

### T · Ouvrir les portes à la première visite

**Fichiers.** `scripts/tutorial/title_screen.gd`, `scripts/tutorial/title_glass.gd`, `scripts/screens/whats_new_card.gd`, `assets/titre/{battant-vitrail.svg,sceau-lanterne.svg,reflet.gdshader}`, `tests/title_portal_capture.gd`.

**Travail.** Donner au lecteur le temps de parcourir les nouveautés. Le bouton ouvre le vitrail et déclenche le survol de la fondation sous le logo ciselé. Réutiliser le lecteur musical existant.

**Recette.** Installer à neuf, lire, fermer, entrer pendant le mouvement, rouvrir avec une sauvegarde et en mouvement réduit. Vérifier le retour réseau, l’accessibilité de la commande et la continuité du même flux musical. Rejouer `version_test.gd`, `audio_test.gd` et le pilote graphique. [Invitation](apres/titre-invitation.png) · [Portail comparé](apres/titre-portail.gif)

### H · Habiller les rues

**Fichiers.** `scripts/city_costumes.gd`, `scripts/city_life.gd`, `assets/resources/parole_marchand.svg`, `tests/rendu2_habitants_capture.gd`.

**Travail.** Affecter les silhouettes selon le métier, donner aux élèves leur tenue et leur livre, faire suivre le chat et le chien sur des trajets existants. Activer les accessoires selon la météo et la saison transmises par R. Partager les poses et borner le nombre de compagnons.

**Recette.** Comparer le parvis et le même carrefour de rue sous trois conditions. Désactiver Météo, changer d’âge, reculer en plan et revenir en mouvement réduit. Contrôler le nombre d’animaux, les lots instanciés et l’arrêt hors champ. [Ouvrier et chien](apres/metier-chien.gif) · [Averse](apres/parapluies.gif) · [Hiver](apres/bonnets.gif)

### R · Raccorder le spectacle à la cité jouable

**Fichiers.** `scripts/city_stage.gd`, `scripts/screens/{city_screen,city_photo,goals_screen}.gd`. Ce propriétaire intègre les points d’appel F et H à la fin de chaque lot.

**Travail.** Raccorder la caméra de la fête, le retour au cadrage normal, les commandes **Ciel / Ville**, la préférence météo des habitants et la restauration de la veillée. Placer l’objectif simultané sous l’annonce du nouvel âge. Garder les gestes, le focus et la sauvegarde du jeu.

**Recette.** Déclencher un passage d’âge en même temps qu’un objectif, quitter pendant les gerbes et revenir. Prendre une photo en regardant le ciel puis retrouver la caméra et le focus. Vérifier `ui_city_test.gd` et le budget de la vue fixe. [Rubans simultanés](apres/fete-age.png) · [Vue Ciel](apres/constellations.png)

### G · Donner une matière aux écrans de gestion

**Fichiers.** `assets/interface/gestion/{comptoir,expedition,chronique,fibres}.svg`, `scripts/strategy_backdrop.gd`, `scripts/ui_fiche.gd`, `scripts/interface_shell.gd`, `scripts/screens/{chronicle_screen,absence_report_view,settings_screen}.gd`.

**Travail.** Installer les trois gravures et leur court mouvement d’entrée. Accorder parchemin, encre, filets et reliures depuis les composants communs. Distinguer visuellement gains et pertes dans le bilan. Les vues de bâtiment héritent de la reliure commune.

**Recette.** Passer du Marché aux Expéditions et à la Chronique par le rail. Ouvrir le bilan, les Réglages et une fiche de bâtiment. Vérifier le contraste, les deux destinations tactiles, les notifications, le défilement et le mode réduit en 390 et 430 points. [Navigation](apres/gestion-navigation.gif) · [Bilan](apres/gestion-bilan.png) · [Réglages](apres/gestion-reglages.png)

### C · Suivre les marchandises et le stock

**Fichiers.** `scripts/screens/{market_screen,caravan_screen,resource_screen,route_illustration}.gd`.

**Travail.** Lire les bornes du contrat, sa progression et son paiement. Retirer le chariot à livraison. Dans une réserve ouverte, distinguer la capacité, la production horaire et l’évolution depuis l’ouverture.

**Recette.** Conclure la vente de quatre bois. Vérifier le départ puis les 16 écus versés à 28 secondes. Suivre une heure de production à +78 et rouvrir le détail pour réinitialiser son point de comparaison. Tester aussi la lecture d’une caravane alliée à deux clients. [Caravane](apres/gestion-caravane.gif) · [Stock](apres/gestion-production.gif)

### I · Identifier la case qui risque d’être perdue

**Fichiers.** `scripts/hex_atlas.gd`, `scripts/screens/{map_screen,tile_sheet}.gd`.

**Travail.** Exploiter l’état d’instabilité de main et son avertissement final pour la teinte, les hachures et le texte de la fiche. Conserver les tracés, les droits de visibilité et les règles de production.

**Recette.** Avec douze habitants et neuf terres pour huit de capacité, suivre l’Affleurement des Silex jusqu’à l’alerte des trois dernières heures. Toucher la case et vérifier habitants manquants, demi-production et échéance. [Atlas comparé](apres/gestion-instabilite.gif) · [Fiche](apres/gestion-case.png)

### Q · Recette et preuves

**Fichiers.** `tests/gestion_capture.gd` et le dossier `rendu2/`. Chaque pilote dédié reste au lot qui en utilise les assertions. Réutiliser `tests/rendu_gif.py`.

**Recette.** Contrôler les mêmes commandes avant et après. Sur iPhone 13, mesurer le premier pincement et le premier passage d’âge à froid, puis les répéter après chauffe. Tester cloches, lecture VoiceOver des fiches, cibles tactiles et reprise audio après interruption. Les chiffres PC, les limites et les dossiers de reproduction figurent dans [la proposition](PROPOSITION.md).
