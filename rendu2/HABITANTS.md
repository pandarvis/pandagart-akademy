# Habitants du parvis et des rues

Au niveau III, les élèves portent la pèlerine et le béret bleu encre de l’Académie, un col doré et un livre grenat. Le chat roux qui accompagne le premier élève a les oreilles pointues et la queue dressée. Le chien du premier ouvrier a le museau allongé, des oreilles tombantes et un collier turquoise.

Les ouvriers gardent leurs affectations et leurs destinations. La hache indique le travail du bois, le marteau et le tablier sombre l’atelier, le pic la carrière. Le jardinier porte un panier de pousses. Les marchands du marché et le conducteur de la charrette se reconnaissent à leur manteau grenat et à une bulle reprenant les écus du jeu. Lorsque la météo de la cité annonce la pluie, les passants ouvrent un parapluie à quartiers. En hiver, ils portent le bonnet à pompon. Le réglage Météo de la cité commande également ces accessoires.

| Prise | À regarder au centre de l’image | Images du jeu |
| --- | --- | --- |
| Parvis des Veilleurs | L’élève longe la fontaine, son chat marche du côté intérieur du tour de cour. | [Avant](avant/eleves-chat.png) · [Après](apres/eleves-chat.png) |
| Carrefour de la Futaie | Le forgeron et son chien croisent un bûcheron. Le jardinier suit la rue avec son panier. | [Avant](avant/metier-chien.png) · [Après](apres/metier-chien.png) |
| Marchand | Le conducteur mène sa charrette de bois à travers la rue avec la bulle d’écus au-dessus de lui. | [Avant](avant/marchand.png) · [Après](apres/marchand.png) |
| Averse | Au même carrefour, les parapluies safran et vert d’eau accompagnent les trajectoires. | [Avant](avant/parapluies.png) · [Après](apres/parapluies.png) |
| Hiver | La neige accroche les toits. Les bonnets à revers et pompons remplacent les chapeaux de jardin. | [Avant](avant/bonnets.png) · [Après](apres/bonnets.png) |

## Fichiers et comportement

- [city_life.gd](../scripts/city_life.gd) attribue les costumes et place les compagnons sur les trajets existants. La charrette conserve les rotations de ses roues. Le costume des ouvriers dépend de leur bâtiment. Le marché fournit la destination des marchands à pied.
- [city_costumes.gd](../scripts/city_costumes.gd) construit puis partage les trois poses de marche de chaque combinaison utilisée. Les compagnons utilisent deux silhouettes et leurs propres trois poses. Le premier élève et le premier ouvrier portent chacun un compagnon, soit deux animaux au maximum.
- [parole_marchand.svg](../assets/resources/parole_marchand.svg) reprend le dessin des écus dans une bulle orientée vers la caméra. Le relief peut la masquer, comme le marchand.
- Dans [city_stage.gd](../scripts/city_stage.gd), la composition de la palette transmet à la rue les deux valeurs de pluie et d’hiver calculées par le climat.

La rue conserve son plafond de 30 passants, son échantillonnage à 24 Hz maximum et son rejet des itinéraires et silhouettes hors champ. Le rendu des accessoires météo utilise un lot d’instances pour les bonnets ou deux pour les parapluies. Au plan, en arrière-plan, en mouvement réduit ou en économie d’énergie, la rue se met au repos avec ses accessoires.

## Recette comparative

Le [pilote commun](../tests/rendu2_habitants_capture.gd) charge la sauvegarde de Bourg III du lot 5 avec trois mages formés sur les deux versions. La cité compte 40 habitants, représentés par 16 passants. Les sept destinations d’ouvriers, leurs trajets et la charrette proviennent de la partie. Le pilote fixe le calendrier civil et échantillonne l’horloge d’ambiance au même instant pour chaque paire. Les séquences d’averse et d’hiver reprennent le cadrage et le temps de marche du carrefour par temps clair.

Sur Windows avec Godot 4.7.2, GL Compatibility, RTX 2080 et audio Dummy, chaque version a produit 5 PNG de 430 × 932 et 180 trames (36 par séquence, 15 images/s). Le témoin est la révision `85906dc`. Les contrôles portent sur les six tenues, les animaux et la bulle, les décomptes de météo, le mode réduit, l’économie d’énergie et le plan. Les recettes historiques des lots 5 et 6 vérifient également les parcours, le repos et les plafonds de rendu.

Les lots 5 et 6 ont terminé avec le code 0. Le lot 6 compte 410 appels estimés au parvis, 536 en rue, 395 à distance moyenne et 239 sur le plan au niveau V, sous les plafonds respectifs de 634, 763, 528 et 302. Un contrôle des 360 trames a retrouvé chaque PNG de référence à la trame 018. Les premières et dernières images diffèrent bien sur chacune des dix séquences. Les deux pilotes graphiques ont imprimé `OK` avant la fermeture de leur console Windows.

```powershell
$env:APPDATA = Join-Path $env:TEMP ("Pandagart-rue-" + [guid]::NewGuid())
godot --audio-driver Dummy --path . --rendering-method gl_compatibility --resolution 430x932 --fixed-fps 30 --disable-vsync --script res://tests/rendu2_habitants_capture.gd -- <dossier-PNG> <dossier-trames> apres
godot --audio-driver Dummy --headless --path . --script res://tests/city_lot5_capture.gd
godot --audio-driver Dummy --headless --path . --script res://tests/ui_city_test.gd -- --lot6-only
```

Dans la copie témoin, employer le même pilote et passer `avant` en dernier argument. Les durées sur iPhone restent à mesurer sur appareil.
