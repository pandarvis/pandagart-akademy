# Pandagart Akademy · Audit du joueur parfait

## Verdict

**La capitale ne peut pas atteindre le maximum avant 36 j 5 h 58 min 07 s de temps de jeu.** Ce plancher vaut pour une partie neuve, même avec des stocks illimités. Le meilleur parcours de l’audit d’origine termine à **36 j 14 h 54 min 18 s**. Avec les correctifs QA 5, le meilleur parcours rejoué termine à **36 j 15 h 44 min 54 s**, soit 50 min 36 s plus tard. La meilleure marge des circuits marchands rejoués passe de **+5** à **−1 écu par unité**.

La référence de ce rapport est le worktree détaché à `b3efa23`. Les mesures headless utilisent Godot 4.7.2 et les fichiers `tools/economy_audit.gd`, `tests/balance_test.gd` et `docs/equilibrage.md` présents dans ce worktree. Les expériences de correction ont été faites dans des copies temporaires.

Une contre-vérification sur une copie de `1ae6998` a reproduit chaque date de chantier et chaque relevé de niveaux des quatre parcours principaux. Les cinq héros ajoutés à ce commit exigent l’académie 3 ou 4 et les trois unités d’élite exigent l’académie 5. Les parcours rejoués utilisent Flamme et les éclaireurs.

`main` a ensuite avancé à `6b9b889` avec la fusion audio. Aucun fichier dans les dépendances des trois scripts headless ne change. Une copie de contrôle avec le nouveau `project.godot`, l’autoload audio et ses sons importés reproduit le plancher, les sondes d’économie et les 71 dates de chantier du meilleur parcours combiné. Le test d’équilibrage passe aussi dans cette copie.

## 1. Parcours mesurés

| Parcours | Avant QA 5 | Après QA 5 | File inactive après QA 5 |
| --- | ---: | ---: | ---: |
| Solo 24 h/24 | 36 j 16 h 14 min 18 s | 36 j 16 h 44 min 11 s | 5 h 24 min 27 s |
| Duo, une capitale prioritaire | 36 j 15 h 28 min 48 s | 36 j 15 h 56 min 10 s | 4 h 36 min 26 s |
| Solo avec marché | 36 j 15 h 27 min 53 s | 36 j 16 h 09 min 08 s | 4 h 49 min 24 s |
| Duo avec marché | 36 j 14 h 54 min 18 s | **36 j 15 h 44 min 54 s** | 4 h 25 min 10 s |

Les quatre parcours rejoués terminent 71 chantiers et atteignent 15 bâtiments au niveau 5. Le simulateur adapté estime la fin d’un combat à partir d’une copie de son état et déclenche les nouvelles sorties lucratives quand un crédit est disponible. Le solo marchand termine à 36 j 16 h 10 min 39 s si on conserve les sondes d’arbitrage de l’ancien parcours. Les parcours restent heuristiques.

### Détail des mesures d’origine

| Parcours | Politique | Capitale maximale | File inactive | Gain sur le solo |
| --- | --- | --- | --- | --- |
| Solo 24 h/24 | combat-sans-carte / librairie | 36 j 16 h 14 min 18 s | 4 h 54 min 34 s | — |
| Duo, une capitale prioritaire | duo-combat-sans-carte / ouverture | 36 j 15 h 28 min 48 s | 4 h 9 min 4 s | 45 min 30 s |
| Solo avec marché et arbitrage | arbitrage-combat-sans-carte / librairie | 36 j 15 h 27 min 53 s | 4 h 8 min 9 s | 46 min 25 s |
| Duo avec marché | combine-combat-sans-carte / ouverture | 36 j 14 h 54 min 18 s | 3 h 34 min 34 s | 1 h 20 min |

Courbe des niveaux achevés. Chaque cellule donne **la somme des niveaux / le nombre de bâtiments au niveau 5**. Les lots vides comptent pour zéro. La fondation est à 4/0 et le maximum à 75/15.

| Jour | Solo | Duo | Marché | Duo + marché |
| --- | --- | --- | --- | --- |
| 0 | 4 / 0 | 4 / 0 | 4 / 0 | 4 / 0 |
| 1 | 26 / 0 | 24 / 0 | 21 / 0 | 19 / 0 |
| 3 | 34 / 0 | 30 / 0 | 30 / 0 | 24 / 0 |
| 5 | 39 / 1 | 37 / 1 | 40 / 1 | 38 / 1 |
| 7 | 42 / 2 | 40 / 2 | 41 / 2 | 39 / 2 |
| 10 | 46 / 3 | 45 / 3 | 47 / 3 | 45 / 3 |
| 15 | 52 / 6 | 50 / 6 | 52 / 6 | 50 / 6 |
| 20 | 55 / 9 | 53 / 9 | 55 / 9 | 53 / 9 |
| 25 | 70 / 10 | 70 / 10 | 70 / 10 | 70 / 10 |
| 30 | 71 / 11 | 71 / 11 | 71 / 11 | 71 / 11 |
| 35 | 74 / 14 | 74 / 14 | 74 / 14 | 74 / 14 |
| Fin | 75 / 15 | 75 / 15 | 75 / 15 |

Académie 5 atteinte à 4 j 9 h 20 min 5 s en solo, 3 j 20 h 45 min 33 s en duo, 3 j 19 h 27 min 40 s au marché et 3 j 7 h 3 min 12 s en duo avec marché. À J30, il reste 4 bâtiments sous le niveau 5 dans chacun de ces parcours.

Les quatre meilleurs parcours exploitent la boucle d’expédition durant les douze premières heures et reportent les chantiers territoriaux. Parmi les parcours joués sans cette boucle, les meilleurs temps sont 36 j 18 h 28 min 19 s en solo, 36 j 16 h 22 min 22 s en duo, 36 j 18 h 3 min 49 s avec marché et 36 j 16 h 21 min 51 s avec duo et marché.

Les parcours partent d’une ville neuve et passent par `CityActions`, `Territory`, `Strategy` et, pour le duo, les fonctions d’ordre et de livraison de `ValleySession`. Ils traitent les échéances de la file urbaine, des caravanes, des recherches, des entraînements et de la carte. Pour les chantiers abordables, le prochain seuil de ressources est estimé à la seconde avec les rendements courants. Une sonde au plus horaire couvre les ordres annexes et les occasions de marché hors arbitrage. Le calendrier du donateur et le choix des chantiers restent heuristiques. Les temps sont les meilleurs obtenus parmi les politiques jouées.

Le calcul indépendant additionne les 11 constructions et les 60 améliorations obligatoires. La même clé `construction` les sérialise. Même avec une bibliothèque fictive de niveau 5 dès la fondation, la somme fait **3 096 391 s**, soit **35 j 20 h 06 min 31 s**. La bibliothèque exige l’académie 4. En appliquant son accélération maximale seulement au chantier 4→5 de l’académie, on obtient **3 131 887 s**. Les parcours avec bibliothèque 4 ont payé **3 151 184 s** de chantiers. Les **5 h 21 min 37 s** d’écart correspondent à la réduction de 48 % contre le maximum théorique de 60 % sur ce dernier chantier. Le niveau 5 de la bibliothèque avant l’académie 5 demanderait de dépasser plusieurs plafonds passifs.

## 2. Leviers et impasses

Les comparaisons de cette section proviennent de l’audit d’origine.

Les écarts ci-dessous comparent les mêmes priorités urbaines, sauf quand la ligne compare explicitement les meilleurs parcours du tableau précédent. Une valeur négative indique un gain de temps.

| Comparaison | Effet sur la date de fin | Observation |
| --- | --- | --- |
| Bibliothèque 4 avant académie 5 | −10 h 43 min 11 s | À inactivité identique, la bibliothèque réduit le dernier chantier de l’académie. |
| Reporter l’expansion et les travaux territoriaux | −6 h 24 min 43 s | À priorité urbaine identique, le bois évite les dépenses de carte au démarrage. Les gisements initiaux restent utilisables. |
| Rattachements gratuits seuls | −3 h 4 min 48 s | Ils gagnent du temps face à la stratégie complète de carte. Le meilleur solo garde les affectations sur les producteurs de la capitale. |
| Ouvriers en affectation automatique seulement | +1 j 14 min 54 s | Remplir les postes vacants, surtout à la carrière et au marché, retire le plus gros blocage de ressources. |
| Couper les recherches économiques | +19 min 29 s | Sylviculture donne +10 % bois, Greffes +12 % herbes, Taille +10 % pierre et Registres +10 % écus. Les recherches à plusieurs jours arrivent après le premier goulot. |
| Bourg vivres, recherche ou aucun | 3 min 31 s au mieux | Variantes à priorité urbaine identique. Le bourg vivres est devant de 211 s, recherche avec cartographie de 185 s, et aucun bourg de 19 s. |
| Alterner les Lanternes et la Tour en solo | −2 h 14 min 1 s | 150 sorties dans les douze premières heures. À J1, 118 habitants contre 36 sans cette boucle. |
| Couper les expéditions ordinaires | 0 s | 50 victoires dans le témoin. Les cristaux sont rarement la ressource qui bloque le chantier. |
| Fer et route vers les trois essences | +2 h 26 min 28 s | Les tâches annexes mobilisent des postes et des ressources. Les trois essences atteignent 105 chacune dans ce parcours. |
| Activer la forge sur la même route | 0 s | Six objets forgés, dont le Prisme d’ambre et le Sceau des Lanternes. |
| Conquérir Cendrecime et Clairval | 0 s | Deux conquêtes. Le bénéfice porte sur la carte et les ressources des cases. |
| Caravanes alliées | −2 h 5 min 57 s | Sans la boucle de combat, 1 581 trajets. Avec elle, le meilleur duo effectue 2 150 trajets de 104 s, dont 32 351 bois et 22 215 pierres livrés au total. |
| Marché et arbitrage | −24 min 30 s | Sans la boucle de combat, +1 416 écus de marge sur les allers-retours identifiés. Le meilleur parcours de marché, avec combat, dégage +84 écus d’arbitrage et revend 181 vivres. |

- **Démarrage.** La séquence qui marche en solo ouvre académie 2, scierie, puis les producteurs au niveau 2. Elle prend la carrière et le marché dès que les stocks le permettent, puis l’académie 4, la bibliothèque 4 et l’académie 5. Après la montée de la carrière et du marché, une longue amélioration laisse le temps de financer la suivante. L’essentiel de l’inactivité de la file survient le premier jour.
- **Bourgs.** La spécialité bois donne ×1,5 aux gisements de bois du bourg. La spécialité vivres améliore le grenier local et réduit les ravitaillements. À douze habitants, recherche porte la cartographie de 0,66 à 1,20 effort/s, soit environ 6 min 04 s contre 3 min 20 s pour 240 points. La file des technologies de la capitale tourne à une seconde d’étude par seconde écoulée. Les bourgs offrent surtout des files de travaux et de rattachement supplémentaires.
- **Expéditions et guerre.** Les Lanternes donnent des herbes et des cristaux. Le Pacte des Cendres ajoute deux cristaux. L’infirmerie réduit le prix en herbes et le mur augmente le butin. Les campagnes sur la carte ont un autre résultat. Le repaire `2:0` est resté un repaire après la victoire, atteinte en 7 h 30 dans la sonde. Clairval a été conquise en 11 h lors de la campagne suivante. La case de vivres de richesse 10 est devenue exploitable et les parcelles de son royaume sont libérées. Le règlement de siège attribue la case en cas de conquête et n’ajoute aucun stock au trésor.
- **Fer, essences et forge.** Les 71 chantiers urbains consomment du bois, des herbes, de la pierre, des écus et des cristaux. Le fer, les essences et les vivres alimentent les systèmes annexes. Une partie qui joue la progression totale conserve les débouchés mesurés par l’audit de référence, dont la forge, les recherches et les fortifications. Pour la course urbaine, il est possible de finir avec zéro fer et zéro essence. Un run qui exploite le givre atteint 105 unités, le plafond de l’académie 5, alors que le bois, les herbes, la pierre, les écus, les cristaux et les vivres remontent respectivement à 19 661, 15 729, 12 452, 9 176, 3 933 et 4 916.
- **Plafonds.** À l’académie 4, la bibliothèque 5 demande 16 675 bois, 12 035 pierre et 3 408 cristaux pour des plafonds de 12 289, 7 783 et 2 458. La caserne, l’écurie et le grenier ont aussi au moins un dépassement. Monter l’académie 5 résout l’impasse passive. La sonde a vérifié que les prix de tous les niveaux 5 rentrent alors dans les réserves. Les achats, les caravanes alliées et le butin peuvent faire dépasser la réserve de production. Il faut donc conserver l’accès à l’académie 5 même dans un parcours sans apport extérieur.

## 3. Boucles et preuves

### Marchés

> **Retiré le 2026-12-06.** Les comptoirs des cités bots ont disparu avec l’ancien Marché, remplacé par les routes commerciales permanentes de `scripts/commerce.gd`. Les sondes `market` et `volume` n’existent plus. Les mesures ci-dessous sont conservées comme historique.

La sonde utilise de vrais ordres avec livraison. Le fonds de roulement initial est de 100 écus et la production du bien est coupée pour isoler le commerce.

| Moment | Cargaison | Achat → vente avant | Achat → vente après | Solde sur 12 cycles avant → après |
| --- | --- | --- | --- | ---: |
| J0 | 3 pierres | Haut-Regain 3 → Val-du-Cerf 7 | 6 → 5 | +144 → −36 écus |
| J7 | 3 bois | Clairval 3 → Silexbourg 8 | 7 → 6 | +180 → −36 écus |
| J18 et J30 | 3 bois | Clairval 3 → Brumelac 8 | 7 → 6 | +180 → −36 écus |

Les stocks des comptoirs regagnent jusqu’à trois unités par période de 90 s jusqu’à leur cible. Les phases se répètent toutes les 540 s. À J30, la même cargaison part d’un fonds de roulement de 1 400 écus. Elle le porte à 1 580 avant le correctif et le ramène à 1 364 après. Chaque siège a ses propres stocks de comptoir, même lorsque les deux sièges partagent l’économie et la carte des bots.

**Aller-retour dans le même comptoir.** À J18, avec marché et écurie 5, Clairval a 34 bois. Acheter 26 bois abaisse son stock à 8. La revente le rétablit à 34. L’achat passe de 78 à 182 écus. La revente rapporte 104 écus dans les deux cas. En 28 min 24 s, douze cycles passent de **+312 à −936 écus**, avec zéro bois net.

**Comptoir après conquête.** L’audit d’origine a vendu du bois à Clairval après sa conquête. Le code actuel ferme ce comptoir et refuse les nouveaux ordres avant tout débit. Une livraison acceptée honorera le prix convenu une seule fois, même si sa destination ferme pendant le trajet.

### Expéditions et population

Avec Flamme, le Pacte des Cendres et douze éclaireurs, la forêt se termine en **150 s**. Chaque victoire rend onze éclaireurs et un blessé. Recruter son remplaçant coûte 5 bois et 3 herbes et dure 13 s. Douze victoires et douze remplacements prennent **32 min 36 s**. Le résultat passe de **+108 à +72 cristaux**, de **+156 à +60 herbes** et reste à **−60 bois**. La ville passait de 14 à 26 habitants pour 16 places. Elle atteint désormais 16 habitants et garde **dix blessés en convalescence**. Les huit premiers départs apportent du butin.

**Alternance Lanternes–Tour du Voile.** Une troupe de 24 éclaireurs gagne la Tour en 150 s sans perte. L’entrée coûte 12 bois et 22 herbes. Quand le départ est récompensé, le butin donne 30 bois et 23 cristaux. Après une première sortie à la Tour, la sonde exécute quatre fois le cycle de deux sorties aux Lanternes et une à la Tour, avec remplacements. En 31 min 44 s avec les ouvriers désaffectés, le solde passe de **+32 bois, +16 herbes et +164 cristaux** à **−28 bois, −56 herbes et +91 cristaux**.

### Rattrapage et horloge

Après le même ordre initial d’académie 2, un saut de trois jours donne les mêmes marchés, stocks, niveaux et population que 72 avances horaires. L’académie finit au bout de 120 s et la file attend un nouvel ordre. Un appel avec une date antérieure laisse la ville à sa date courante. `Game._timestamp` et `ValleySession._timestamp` lisent l’heure système. La borne s’exprime donc en temps de jeu. En vallée, seul l’hôte fournit l’horloge. Une garantie en jours réels en solo doit couvrir la confiance dans la date locale et la sauvegarde.

## 4. Ajustements appliqués

1. **La file unique et les facteurs `[1, 72, 420, 1340]` fixent la durée.** À quatre visites, la référence finit à **50 j 16 h 15** et à six visites à **46 j 16 h 15** après les correctifs.
2. **Les six comptoirs partagent les mêmes bornes à chaque phase.** Après l’arrondi, `achat = max(achat_brut, P)` et `vente = clamp(vente_brute, 1, P - 1)`, où `P = BotCities.PRICES[bien]`. Les références sont bois 7, herbes 4, cristaux 9, pierre 6, vivres 2 et fer 8. Un aller-retour du même bien coûte au moins un écu par unité. La vente de surplus rapporte des écus à l’arrivée, même avec une caisse vide au départ.
3. **La conquête ferme le comptoir.** Dans un monde lié à une carte, la cotation exige un royaume présent. Le panneau ne liste que les destinations actives. Les contrats acceptés avant la conquête se terminent à l’échéance prévue.
4. **Le logement fixe l’admission immédiate des blessés.** Les blessés en attente restent hors main-d’œuvre et figurent à la chronique. Une échéance horaire permet de les accueillir dans la limite des places libres et des vivres disponibles, à raison d’un vivre par admission. La file d’attente et son échéance sont sauvegardées.
5. **Chaque capitale commence avec huit crédits de butin.** Le départ réserve un crédit si disponible. Un échec le rend. Le premier départ depuis un seau plein lance une recharge de trois heures. Chaque tranche écoulée rend un crédit jusqu’à huit, même après une absence. Les sorties classiques affichent le délai avant un départ sans butin. Les campagnes contre un repaire utilisent le même seau.

La borne est exprimée en temps de jeu. Pour une garantie en jours civils, une future horloge faisant autorité devra aussi couvrir les changements de date et les sauvegardes locales.

## 5. Garde-fous de `tests/balance_test.gd`

- Calculer le plancher avec les **constructions initiales et toutes les améliorations**. Déduire les sites des catalogues et tester le raccourci théorique maximal de la bibliothèque. Exiger au moins `30 * DAY`, même avec les stocks nécessaires à chaque action. Tester le refus atomique d’un second chantier avec une réserve pleine, puis l’échéance après rechargement et rattrapage.
- Rejouer les variantes solo, duo et marché sur des cartes neuves. Vérifier 71 chantiers achevés, 15 bâtiments au niveau 5, `maximum == somme_durées + inactivité`, et `maximum >= 30 * DAY`. Garder le parcours quatre visites à 35–60 jours et les contrôles d’activité, nourriture et forge existants. Éviter de figer les secondes exactes d’une heuristique.
- Énumérer tous les biens, villes et phases du marché avec des stocks vides, nominaux, pleins et hérités, aux niveaux 0 et 5 du marché. Vérifier les bornes `achat >= P` et `vente <= P - 1`. Rejouer les circuits à trois unités et le lot de 26 au même comptoir. Lors d’une conquête, vérifier qu’un nouvel ordre ne débite rien et que la cargaison existante est livrée une fois.
- Enchaîner douze victoires au Bois des Lanternes en remplaçant les blessés. Vérifier le lien entre pertes, vivres, logements et population active. Tester le neuvième départ, une seconde avant et au moment de la recharge, l’échec, les sauvegardes et le rattrapage du seau.
- Vérifier que les coûts d’accès à l’académie 5 tiennent dans les réserves du niveau précédent et que toutes les dernières améliorations sont finançables dès l’académie 5. La suite `exchange_test.gd` couvre le débit au départ et la livraison unique des caravanes alliées après rechargement.
- Comparer un saut de 72 h à une progression horaire avec le même ordre de chantier et vérifier les stocks, les marchés, les niveaux et la population. Tenter aussi une date antérieure à l’horloge de la ville.

## Reproduire

Lancer les commandes à la racine du dépôt avec Godot 4.7.2 standard (build officiel `4.7.2.stable.official.ed1daf0bf`). Le simulateur imprime les niveaux, les réserves, les flux et les heures exactes de début et de fin des chantiers en JSON. `tools/economy_audit.gd` rejoue les parcours à quatre et six visites. [Simulateur joueur parfait](../tools/perfect_player_audit.gd)

```powershell
$godot = 'C:\Users\gilge\AppData\Local\Temp\Pandagart-Godot\Godot_v4.7.2-stable_win64_console.exe'
& $godot --headless --audio-driver Dummy --path . --import
& $godot --headless --audio-driver Dummy --path . --script res://tools/perfect_player_audit.gd -- --bound
& $godot --headless --audio-driver Dummy --path . --script res://tools/perfect_player_audit.gd -- --probes
& $godot --headless --audio-driver Dummy --path . --script res://tools/perfect_player_audit.gd -- combat-sans-carte --policy=librairie
& $godot --headless --audio-driver Dummy --path . --script res://tools/perfect_player_audit.gd -- duo-combat-sans-carte --policy=ouverture
& $godot --headless --audio-driver Dummy --path . --script res://tools/perfect_player_audit.gd -- marche-combat-sans-carte --policy=librairie
& $godot --headless --audio-driver Dummy --path . --script res://tools/perfect_player_audit.gd -- combine-combat-sans-carte --policy=ouverture
& $godot --headless --audio-driver Dummy --path . --script res://tests/balance_test.gd
```

Le 2026-12-06, les scénarios `arbitrage*` et les sondes `market` et `volume` ont été retirés avec l’ancien Marché. Les scénarios `marche*` et `combine*` ouvrent désormais la route commerciale la plus rentable dès qu’un marché a une place libre. Les gains arrivent avec l’horloge de la carte. Leurs mesures ne sont donc plus comparables à celles des tableaux ci-dessus, qui datent des comptoirs.
