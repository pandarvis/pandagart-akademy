# Cités du jeu — playtest de l’IA

Les campagnes utilisent Godot 4.7.2, l’horloge ×1 000 et les politiques de joueur habituelles. Le simulateur compte les décisions du conseil à partir des 61 relevés de J0 à J60. Les premières mesures ont révélé qu’une garnison recréée quotidiennement, puis privée de solde, pouvait faire monter artificiellement la population. L’accueil des vétérans a été borné à la population visée par le rythme des sièges. Les chiffres ci-dessous viennent des campagnes rejouées après l’intégration des réglages du Test grandeur nature 4.

## Campagnes à J60

| Profil | Graine | Jours | Routes ouvertes / fermées | Entrées en guerre | Paix proposées / acceptées | Trahisons | Subsides versés / demandés | Terres hors capitale à J60 | Écarts |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| Prudent | 1701 | 60 | 44 / 23 | 0 | 0 / 0 | 0 | 11 / 1 | 4–10 | 0 |
| Prudent | 2759 | 60 | 45 / 24 | 0 | 0 / 0 | 0 | 16 / 2 | 4–10 | 0 |
| Guerrier | 2759 | 60 | 48 / 27 | 13 | 14 / 6 | 0 | 11 / 0 | 0–10 | 0 |
| Couple coopératif | 1701 | 60 | 48 / 38 | 0 | 0 / 0 | 0 | 4 / 4 | 9–10 | 0 |

Une paix acceptée dans ce tableau est une décision de cité lors de son conseil. Les acceptations immédiates en réponse à un ordre de joueur apparaissent dans la Chronique du siège. Le seuil des 30 jours est dépassé dans ces campagnes. Dans les trois campagnes solo, le rang a coïncidé avec la cible à chaque relevé et les six cités atteignent le rang V et la cible de 42 000 habitants à J60. Les écarts de population observés en cours de campagne restent transitoires après les hausses de population des joueurs. Dans le Couple, les deux sièges atteignent l’Académie V à J10,64 et J11,27. Les six cités atteignent le rang V et la cible de 49 000 habitants à J60. Le plafond de dix terres hors capitale a été tenu dans les quatre campagnes.

Chez Prudent, Clairval demande un subside à J16 avec la graine 1701, puis à J33 et J53 avec la graine 2759. La première partie donne cinq subsides au joueur, la seconde un seul. Les autres vont aux cités du jeu. Sans conflit provoqué par le joueur, le commerce, les rattachements et les subsides dominent les décisions actives. En vallée à deux, Brumelac aide Lunargent à J29 et Val-du-Cerf vient en aide à Pandagart à J34. Deux autres dons sont versés entre cités du jeu.

Chez Guerrier, les cités entrent dans des guerres déjà ouvertes. Clairval accepte la paix de Haut-Regain à J25 et celle de Silexbourg à J26. Cendrecime pose puis lève deux blocus, de J16 à J18 et de J35 à J39. Le journal des conseils compte neuf recrutements et cinq démobilisations. Aucune trahison n’a été observée dans les campagnes ordinaires.

## Épreuves ciblées

- Un siège reste épargné pendant 60 jours à l’Académie II, même face à une cité hostile et en contact. À l’Académie III, le scénario observe une déclaration et un départ d’armée exactement 12 h plus tard. Une seconde offensive est refusée et une nouvelle déclaration contre le même adversaire redevient possible au terme du répit de 14 jours.
- Une cité peu loyale peut rejoindre le camp opposé à son ancien allié. Le test applique l’option à cette situation précise, vérifie le changement de camp et la lettre adressée à l’ancien allié. La cité loyale écarte cette option.
- Un don de 300 écus améliore la relation et produit un remerciement pour le donateur. Les attaques la dégradent, puis le souvenir et l’humeur s’estompent. Le scénario réseau reçoit les lettres séparément pour chaque siège, avec un libellé d’humeur public.
- À graine fixe, trois jours avancés par pas ou rattrapés d’un coup produisent les mêmes territoires, économies et routes. Le rechargement conserve l’état du tirage et ne rejoue pas le conseil déjà passé.

## Rejouer

Le premier essai se rejoue avec cette commande.

~~~text
Godot --headless --audio-driver Dummy --path . --script res://tools/playtest/run_all.gd -- --days=60 --time-scale=1000 --profile=prudent --seed=1701 --output=ia-fusion-1701-prudent
~~~

Les journaux sont écrits dans `build/playtest/<sortie>/<profil>/journal.json`. Pour le Prudent et le Guerrier de la seconde graine, utiliser `--seed=2759` et le profil correspondant. Supprimer l’option `--profile` pour lancer toutes les politiques du simulateur avec la même graine. Le Couple a été lancé avec le profil `couple` et la graine 1701.
