# Nuits et fête de l’Académie

Dans la cité, ouvrir l’appareil photo et toucher **Ciel**. Le glissement tourne autour du sujet et relève le regard. Le pincement règle la distance. **Ville** et **Retour** rétablissent la vue plongeante. La Lanterne brille au-dessus du parvis à l’ouverture. Un glissement horizontal permet de découvrir un second dessin, le Chemin. Les deux constellations occupent des directions fixes dans le ciel.

En juin, juillet et août, les lucioles occupent dix bosquets réels de la vallée par nuit claire. Un nouveau rang d’âge confirmé dans la cité pavoise le parvis de deux guirlandes, fait sonner trois cloches de bronze et relève la caméra vers l’Académie. La nuit, six gerbes dorées, menthe et lilas accompagnent le passage. Le ruban d’âge garde la place supérieure. Un objectif simultané reste lisible sur une seconde ligne d’annonce au bas de la cité.

Le soir du passage, l’aurore dérive au-dessus des arbres. Elle peut se retrouver en rouvrant la même cité ce soir-là. La veillée s’achève à 5 h locales. Le rang et le soir sont mémorisés dans un fichier de présentation par dossier et date de fondation. Une autre fondation dans le même emplacement repart avec son propre ciel. Charger la partie ne rejoue ni la cérémonie ni la cloche. Les objectifs, les ressources et la durée du chantier restent calculés par la simulation habituelle.

## Prises comparatives

Godot 4.7.2 Compatibility, NVIDIA RTX 2080, 430 × 932. Même cité au rang II, même commande d’amélioration, même heure locale injectée, le 12 juillet à 23 h 15 par temps clair. Les portraits proviennent du framebuffer du jeu. Le pilote déroule 30 images simulées par seconde et conserve une image sur deux. Le témoin est le commit `85906dc`. Pour les deux angles d’horizon, le pilote reproduit dans la caméra de ce témoin la perspective et le panoramique du nouveau bouton **Ciel**.

| Prise | Avant | Après | Trames par version |
| --- | --- | --- | ---: |
| Lucioles du parvis | [PNG](avant/lucioles.png) | [PNG](apres/lucioles.png) · [GIF comparatif](apres/lucioles.gif) | 16 |
| La Lanterne, appareil photo puis Ciel | [PNG](avant/constellations.png) | [PNG](apres/constellations.png) · [GIF comparatif](apres/constellations.gif) | 18 |
| Confirmation de l’âge III et recul vers l’horizon | [PNG](avant/fete-age.png) | [PNG](apres/fete-age.png) · [GIF comparatif](apres/fete-age.gif) | 39 |
| Retour aux rues et salves du bourg | [PNG](avant/feux-magiques.png) | [PNG](apres/feux-magiques.png) · [GIF comparatif](apres/feux-magiques.gif) | 24 |
| Aurore de la veillée après le passage | [PNG](avant/aurore.png) | [PNG](apres/aurore.png) · [GIF comparatif](apres/aurore.gif) | 18 |

Les trames portent les noms de scène du tableau dans `%TEMP%/Pandagart-rendu2-trames-avant` et `%TEMP%/Pandagart-rendu2-trames-apres`. La comparaison du parvis comprend aussi les costumes et les autres modifications de présentation de cette passe.

## Son, accessibilité et charge

Le carillon associe les fréquences propres du bourdon, de la tierce et de la nominale de chaque cloche. Le bus **Effets** applique le volume et la sourdine du joueur. Le fichier PCM mono original dure 2,82 s à 22 050 Hz. Mesure du fichier à −24,05 LUFS et −17,00 dBFS en crête. Les vérifications automatiques ont utilisé le pilote audio Dummy. [Écouter le WAV](../assets/audio/effets/carillon.wav)

Le mouvement réduit et l’économie d’énergie conservent le ciel et les fanions fixes, avec le carillon si le son est actif. Ils coupent le mouvement automatique de caméra, les salves et les lucioles. La fête animée retire son décor au bout de 8 s, la version fixe au bout de 4 s. Les effets masqués ou sortis de la scène cessent de solliciter l’horloge d’ambiance.

Les 120 lucioles partagent un seul MultiMesh. Les 204 étincelles nocturnes en partagent un second pendant la fête. Guirlandes et mâts forment une surface. Les figures célestes sont calculées uniquement dans leurs deux secteurs de nuit. Le lot 6 estime au niveau V 410 appels au parvis, 536 en rue, 395 à mi-distance et 239 en plan. Ces quatre chiffres viennent du banc headless. Les captures graphiques et le comptage du banc n’établissent pas une cadence sur téléphone.

## Reproduction et vérification

Le pilote [nuits_fete_capture.gd](../tests/nuits_fete_capture.gd) hérite de [rendu_capture.gd](../tests/rendu_capture.gd). Lui passer le dossier PNG, le dossier de trames et `avant` ou `apres` après les arguments `--audio-driver Dummy --resolution 430x932 --fixed-fps 30 --script res://tests/nuits_fete_capture.gd --`. Utiliser un profil temporaire distinct par lancement. Les deux exécutions ont produit les cinq séries. Le pilote après vérifie le passage, le carillon, la réouverture le même soir, le lendemain, la nouvelle fondation, le mouvement réduit et l’économie d’énergie. Les suites `ui_city_test.gd -- --lot6-only`, `ui_city_test.gd -- --motion-only` et `audio_test.gd` réussissent. Le pilote graphique city_photo_test.gd valide également le cadrage tactile, l’export PNG et le retour. Les deux suites de ville headless et le pilote photo signalent des ressources encore en usage à la fermeture du moteur.

Le raccord de jeu se trouve dans [city_screen.gd](../scripts/screens/city_screen.gd), [city_stage.gd](../scripts/city_stage.gd), [city_photo.gd](../scripts/screens/city_photo.gd) et [goals_screen.gd](../scripts/screens/goals_screen.gd). Le ciel et les saisons relèvent de [city_climate.gd](../scripts/city_climate.gd) et [ciel.gdshader](../assets/ville/ciel.gdshader). Le décor et les deux lots de particules sont dans [city_festival.gd](../scripts/city_festival.gd), [city_fireflies.gdshader](../scripts/city_fireflies.gdshader) et [city_fireworks.gdshader](../scripts/city_fireworks.gdshader). Le carillon se régénère avec `node tools/generate_audio.mjs --carillon` et figure dans la banque de [audio_director.gd](../scripts/audio/audio_director.gd).
