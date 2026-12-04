# Pandagart Akademy · Direction artistique

## La vallée après les cours

À la tombée du jour, on reconnaît l’Académie à son atelier vitré, au pont qui la relie au bourg et aux deux lanternes suspendues sur le chemin. Celle de la rive opposée compte autant que celle de l’école. Cette paire de lumières revient dans les envois vers l’autre cité et donne un visage au jeu à deux.

Le dessin part des volumes en aplats de [`assets/pandagart.svg`](../assets/pandagart.svg) et de la baie de vitrail déjà présente derrière Maëlys. La lumière arrive en haut à gauche. Un toit se lit en deux pans, une joue en deux valeurs, le relief d’un cachet en trois. Dans la vallée, les crêtes lointaines perdent leurs contours dans le mauve. Le pont, les familiers et les commandes gardent des silhouettes franches.

## Couleurs pour la lecture

Le thème est construit dans [`scripts/ui.gd`](../scripts/ui.gd). Les rapports ci-dessous sont calculés sur les aplats opaques par luminance relative sRGB. Pour les phrases courtes comme pour les prix, viser au moins 4,5 pour 1. Les couples suivants restent lisibles sur la surface la plus claire de leur famille.

| Premier plan | Fond | Rapport | Emploi |
| --- | --- | ---: | --- |
| Ivoire `#F7EDDB` | Nuit `#122025` | 14,4 | Titre, retour au jeu |
| Ivoire `#F7EDDB` | Panneau `#30454B` | 8,7 | Corps, quantités, noms |
| Brume `#C0D6CE` | Panneau `#30454B` | 6,6 | Provenance, légendes |
| Sauge grise `#A6BDB4` | Panneau `#30454B` | 5,1 | Renseignements secondaires |
| Laiton clair `#EFD5A3` | Ruban `#293E43` | 7,9 | Inscription du bandeau |
| Encre `#263537` | Parchemin `#F1E2C2` | 10,0 | Dialogue, registre, coûts |
| Menthe `#B3DFCB` | Surface `#223238` | 9,1 | Destination de l’autre cité, focus |
| Argile claire `#EFB09F` | Surface `#223238` | 7,2 | Alerte accompagnée d’un verbe |

Les cires emploient une empreinte claire sur un centre sombre. La coche ambre (`#FFF1CA` sur `#844D26`, 6,1), le triangle garance (`#FFF1DA` sur `#803D49`, 7,0) et les deux sillons verts (`#E1F7D9` sur `#306359`, 6,1) se distinguent aussi en niveaux de gris. Le sceau accompagne le libellé de l’action. La pastille marque une nouvelle entrée, dont le libellé reste accessible dans la liste.

## Les ordres et leurs devises

| Ordre | Champ et liseré issu du thème | Signe à reconnaître | Devise |
| --- | --- | --- | --- |
| Cercle de l’Aube | Indigo `#444B70`, pervenche `#9FA9D8` | Une mèche de verre pousse entre deux cotylédons. Le haut de l’écu s’élève avec elle. | « Gardons la mèche verte. » |
| Pacte des Cendres | Prune `#603D50`, rose de forge `#BD8998` | Les mâchoires écartées d’un creuset tiennent une goutte incandescente. Les pans de l’écu sont rabattus. | « Sous la scorie, la veille. » |
| Royaumes humains | Fer `#484952`, étain chaud `#A79785` | Un pont entre deux bornes de poste, avec son reflet sous l’arche. Le front de l’écu est droit. | « D’une arche à l’autre. » |

Le signe de laiton atteint respectivement 5,9, 6,5 et 6,3 pour 1 sur ces champs. Les devises se lisent sous le grand blason dans le Grimoire. Chaque SVG en porte également le texte dans sa description. Pour une impression ou un marqueur teinté, l’empreinte est blanche avec des ouvertures transparentes.

## Lettres et surfaces

- **Cormorant Garamond** ([`assets/CormorantGaramond.ttf`](../assets/CormorantGaramond.ttf)) donne leur voix au titre, aux noms de héros, aux devises et aux têtes de chapitre. Viser 24 à 30 px à l’écran pour un intitulé, 19 à 21 px pour une devise isolée. Le titre d’accueil utilise les contours de la police du jeu, avec une seconde ligne en petites capitales espacées à la composition.
- **Instrument Sans** ([`assets/InstrumentSans.ttf`](../assets/InstrumentSans.ttf)) sert aux commandes, conseils d’Iris, délais et quantités. Viser 16 à 18 px pour le texte courant, 14 px pour une légende brève. Aligner les prix à droite dans les listes. Réserver une seconde ligne aux phrases longues.
- **Parchemin.** Un champ ivoire mat, deux filets et un coin replié suffisent. Le champ central reste uni sous toute longueur de texte.
- **Cire.** Une seule coulée irrégulière, un bourrelet éclairé par le haut et une empreinte centrée. Réserver la cire à la commande qui engage la cité ou à un envoi entre les deux joueurs.
- **Laiton.** Le métal apparaît là où une main pourrait toucher l’objet, aux coins du registre, sur un anneau, au bord d’une lanterne. Un éclat bref suffit.
- **Vitrail.** Une âme ardoise sépare de grands pans de verre. Employer un ton froid pour le pan à l’ombre et un ambre pâle au voisinage d’une flamme. Garder les parties les plus claires derrière les fenêtres.

## Tailles, zones sûres et composition

Les dimensions d’usage ci-dessous sont celles de l’image à 390 × 844. Le projet compose sur 430 × 932. Mesurer aussi le résultat après sa réduction (environ 0,907), en particulier les polices et les cibles tactiles.

| Élément | Source → usage | Construction |
| --- | --- | --- |
| Blason | 256 → 32 px au minimum pour le modèle complet | Réserver 16 unités périphériques. Construire le signe principal avec des pleins d’au moins 10 unités. Les doubles filets sont décoratifs. À petite taille, l’empreinte privilégie un contour de 11 unités. |
| Familier | 128 → 64 à 96 px | Garder les traits du visage dans les 8 unités de garde. Les extrémités peuvent approcher ce bord. Contour de 2,8 unités, ombre courte sous les pattes, point clair dans l’œil. |
| Sceau et pastille | 96 → 44 à 48 px ; 32 → 20 à 26 px | Empreinte de 4 à 6 unités sur le cachet, cerne autour de la pastille. Réserver au bouton une cible d’au moins 44 × 44 à l’écran, y compris si son icône est plus petite. |
| Cadre parchemin | 96 × 96 → largeur de fiche | Dans un `NinePatchRect`, fixer gauche, haut, droite et bas à **24 px** à l’échelle de texture 1. Centre rempli, axes en étirement. Taille minimale 48 × 48 ; commencer le texte à 24 px du bord. L’aperçu montre une fiche de 354 × 121. |
| Ruban et séparateur | 320 × 56 et 256 × 24 | Centrer le titre dynamique entre x = 50 et 270 et y = 8 et 34 sur le ruban source. Conserver les proportions. Le filet orné se lit sur surface sombre. |
| Accueil | 390 × 844 | Afficher l’image entière en conservant son ratio. Réserver **x = 44 à 346, y = 550 à 760** aux boutons. Ancrer les contrôles à la zone sûre réelle de l’appareil. Le titre est dessiné dans l’image et peut recevoir son équivalent accessible sur le conteneur. |

## Familiers au repos

Chaque dessin se présente sur fond transparent. Pour une boucle, garder les pattes à la même hauteur et réutiliser l’ombre fixe. Deux images donnent un repos et un geste. Avec trois, intercaler une pose à mi-course au retour. Espacer les gestes de quelques secondes ; une image fixe convient au mode de mouvement réduit.

| Héros · identifiant | Familier et lien avec le personnage | Mouvement proposé |
| --- | --- | --- |
| Maëlys Braisevive · `flamme` | **Tisonnière**, salamandre à plaques chaudes ; le bout de sa queue signale le foyer que Maëlys surveille. | 3 images. Queue basse, braise levée, redescente. |
| Orren Scriptorune · `runes` | **Marge**, hibou d’ardoise ; ses barres de poitrine rappellent les encoches d’une tablette de scribe. | 2 images. Paupières ouvertes puis abaissées à l’unisson. |
| Liora Sèveclaire · `vie` | **Goutte-Jonc**, crapaud dont le front accueille une plantule du sachet de Liora. | 3 images. Gorge gonflée, pousse penchée, repos. |
| Agathe Cléclose · `agathe` | **Pannette**, chatte couleur de buis ; une petite clef pend à son collier silencieux. | 2 images. Seule la pointe de la queue change de côté. |
| Nérée Gelargent · `givre` | **Ourlet**, renard des neiges ; son panache protège une attache de cuivre du gel. | 3 images. Museau levé, panache resserré, détente. |
| Sélène Pasdombre · `ombre` | **Entaille**, phalène aux jointures de cuivre ; ses ailes refermées se perdent dans le mantelet de Sélène. | 2 images. Replier légèrement les deux ailes autour du corps. |
| Silve Contrepoids · `silve` | **Bouterolle**, cloporte dont les plaques emboîtées reprennent le galbe du pavois. | 3 images. Antennes levées, tête rentrée, sortie à mi-course. |
| Izel Lieverre · `izel` | **Ménisque**, escargot d’essai ; les deux teintes de sa coquille forment une ligne de niveau. | 2 images. Incliner la ligne de liquide et un œil. |
| Constance Delorme · `constance` | **Reprise**, vanneau de ralliement ; son jabot porte un triangle garance repris d’un point clair. | 3 images. Jabot soulevé, huppe en arrière, repos. |
| Bastien Rivet · `bastien` | **Rondelle**, taupe d’atelier ; une lentille en laiton lui sert à inspecter les petits mécanismes. | 2 images. Déplacer le reflet sur la lentille, museau avancé. |
| Aubin Taillepart · `aubin` | **Demi-Mesure**, hamster qui serre un épi entamé contre sa joue, comme son maître serre le registre. | 2 images. Une joue se remplit et masque une partie de l’épi. |
| Ysée Courteplume · `ysee` | **Double-Coup**, sa chouette à face de cœur, porte le tube du courrier en bandoulière. | 3 images. Deux inclinaisons du bec avec retour au repos. |

## Les mots d’Iris

Iris vouvoie le joueur. Elle connaît le poids d’un sac et le nom de celle qui l’attend. Une phrase d’ambiance se fonde sur un détail que le joueur peut voir ou entendre. Une consigne nomme l’action avec le libellé affiché. Les temps, coûts et conséquences restent explicites dans l’interface.

- **À la première lanterne** — « Posez-la près de la fenêtre. Depuis l’autre rive, on saura où vous trouver. »
- **Avant un envoi** — « L’autre cité attend ce bois. Touchez Envoyer pour faire partir la caravane. »
- **À l’Académie** — « La cloche a fini de sonner. Dans la galerie, on entend encore une plume courir sur le papier. »

Ce sont des propositions éditoriales pour le ticket d’intégration. Les dialogues et la progression actuels se trouvent dans [`scripts/tutorial/texts.gd`](../scripts/tutorial/texts.gd).
