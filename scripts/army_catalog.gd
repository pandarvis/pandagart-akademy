extends RefCounted
## Référentiel d’armée indépendant de la scène, indexé par identifiants stables.

const FACTIONS := {
	"aube": {"name": "Cercle de l’Aube", "description": "Les académies de Clairval protègent les bourgs alliés et leurs bois enchantés."},
	"cendres": {"name": "Pacte des Cendres", "description": "Les sorciers de Cendrecime convoitent les gisements rares et lient des créatures à leurs forges."},
	"humains": {"name": "Royaumes humains", "description": "Les cités humaines du XIXe siècle s’appuient sur leurs régiments, leurs chevaux et leur industrie."},
}

const STAT_KEYS := ["attack", "defense", "shield", "hp", "morale", "initiative", "efficiency"]
## Prix de 100 gardes (army_units.gd COST_LOT), soit 8 bois et 4 herbes pour dix gardes.
const GUARD_TRAINING_COST := {"bois": 80, "herbes": 40}

# hp représente les PV d’un seul combattant. shield est une protection fixe.
# morale et efficiency sont exprimés de 0 à 100. Pour le futur moteur, la part
# de morts partira de 30 % si le camp qui frappe est l’agresseur, 15 % si c’est
# le défenseur, plus l’efficacité de l’attaquant en points ± les autres bonus.
const UNITS := {
	"garde": {
		"faction": "aube", "name": "Garde de Clairval", "role": "ligne", "tags": [],
		"description": "Forme un rang serré avec les écus d’ardoise offerts par les bourgs alliés.",
		"stats": {"attack": 10, "defense": 16, "shield": 6, "hp": 34, "morale": 95, "initiative": 11, "efficiency": 4},
	},
	"arcaniste": {
		"faction": "aube", "name": "Arcaniste de l’Aube", "role": "mage", "tags": ["magique"],
		"description": "Guide ses projectiles avec un prisme de vitrail ambré.",
		"stats": {"attack": 18, "defense": 8, "shield": 3, "hp": 22, "morale": 90, "initiative": 14, "efficiency": 9},
	},
	"eclaireur": {
		"faction": "aube", "name": "Éclaireur des futaies", "role": "tireur", "tags": [],
		"description": "Balise les chemins des caravanes et couvre les replis à l’arc court.",
		"stats": {"attack": 12, "defense": 8, "shield": 1, "hp": 23, "morale": 90, "initiative": 20, "efficiency": 6},
	},
	"cerf_lanterne": {
		"faction": "aube", "name": "Cerf-lanterne", "role": "creature", "tags": ["magique"],
		"description": "Cet esprit des Lanternes guide les voyageurs avant de charger, ramure éclairée.",
		"stats": {"attack": 16, "defense": 11, "shield": 2, "hp": 31, "morale": 85, "initiative": 22, "efficiency": 7},
	},
	"veille_vitrail": {
		"faction": "aube", "name": "Veilleur du vitrail", "role": "mage", "tags": ["magique"],
		"description": "Les veilleurs tirent de leurs panneaux de verre une lumière assez solide pour tenir la porte du collège.",
		"stats": {"attack": 23, "defense": 16, "shield": 6, "hp": 36, "morale": 95, "initiative": 13, "efficiency": 10},
	},
	"legionnaire_cendres": {
		"faction": "cendres", "name": "Légionnaire de Cendrecime", "role": "ligne", "tags": [],
		"description": "Avance derrière un pavois de fer noir dont les rivets sont encore rouges.",
		"stats": {"attack": 14, "defense": 14, "shield": 5, "hp": 36, "morale": 85, "initiative": 10, "efficiency": 10},
	},
	"arbaletrier_scories": {
		"faction": "cendres", "name": "Arbalétrier des scories", "role": "tireur", "tags": [],
		"description": "Observe les brèches à travers une visière de verre fumé et y décoche ses traits.",
		"stats": {"attack": 17, "defense": 7, "shield": 0, "hp": 24, "morale": 80, "initiative": 15, "efficiency": 13},
	},
	"cendromancien": {
		"faction": "cendres", "name": "Cendromancien", "role": "mage", "tags": ["magique"],
		"description": "Tire de ses encensoirs une poussière qui se vitrifie au contact de l’air.",
		"stats": {"attack": 20, "defense": 7, "shield": 2, "hp": 21, "morale": 85, "initiative": 13, "efficiency": 16},
	},
	"molosse_cendres": {
		"faction": "cendres", "name": "Molosse des scories", "role": "creature", "tags": ["magique"],
		"description": "Court avec son collier de forge brisé. Ses empreintes fument sur la pierre froide.",
		"stats": {"attack": 19, "defense": 10, "shield": 1, "hp": 33, "morale": 75, "initiative": 21, "efficiency": 14},
	},
	"portier_du_four": {
		"faction": "cendres", "name": "Portier du four", "role": "ligne", "tags": [],
		"description": "Les portiers s’abritent derrière des battants de four montés sur un harnais de levage.",
		"stats": {"attack": 17, "defense": 22, "shield": 9, "hp": 44, "morale": 90, "initiative": 8, "efficiency": 11},
	},
	"fusilier": {
		"faction": "humains", "name": "Fusilier de ligne", "role": "ligne", "tags": [],
		"description": "Tient le rang au son du tambour et referme les intervalles à la baïonnette.",
		"stats": {"attack": 13, "defense": 13, "shield": 0, "hp": 31, "morale": 95, "initiative": 12, "efficiency": 8},
	},
	"tirailleur": {
		"faction": "humains", "name": "Tirailleur des bourgs", "role": "tireur", "tags": [],
		"description": "Se déploie par paires et tire depuis les talus avec une carabine rayée.",
		"stats": {"attack": 16, "defense": 8, "shield": 0, "hp": 23, "morale": 90, "initiative": 18, "efficiency": 12},
	},
	"dragon_monte": {
		"faction": "humains", "name": "Dragon monté", "role": "cavalerie", "tags": [],
		"description": "Chevauche le long des routes de poste et met pied à terre pour tenir les ponts.",
		"stats": {"attack": 15, "defense": 11, "shield": 2, "hp": 32, "morale": 90, "initiative": 24, "efficiency": 9},
	},
	"artilleur": {
		"faction": "humains", "name": "Servant de batterie", "role": "artillerie", "tags": [],
		"description": "Sert une pièce de campagne avec un avant-train qui alourdit ses déplacements.",
		"stats": {"attack": 24, "defense": 6, "shield": 0, "hp": 25, "morale": 85, "initiative": 6, "efficiency": 18},
	},
	"guide_du_relais": {
		"faction": "humains", "name": "Guide du relais", "role": "tireur", "tags": [],
		"description": "Choisis parmi les courriers de nuit, ces guides couvrent les courbes de la route depuis les bornes de poste.",
		"stats": {"attack": 21, "defense": 12, "shield": 2, "hp": 30, "morale": 95, "initiative": 23, "efficiency": 14},
	},
}

# Une jauge pleine rend l’active disponible. Son usage vide sa jauge, puis la
# recharge se mesure en points par tour. Les effets actifs sont des données,
# proportionnelles à la force menée (battle_engine.gd) : percent est la part de
# l’attaque totale (dégâts bonus, percée), des PV totaux debout (barrière, soin)
# ou de la frappe adverse retenue (interruption) ; amount reste en points de moral.
# Les passives partagent le format des modificateurs décrit dans army_stats.gd.
# Elles s’appliquent aux troupes de toutes les factions, en pourcentage : la
# première sans condition (part générale), la suivante pour les troupes de
# prédilection. Repère tenu par tests/balance_test.gd : à troupes égales, un
# héros de niveau 1 vaut 20 à 40 % d’effectifs en plus, à 5, 20 ou 80 combattants ; ses niveaux
# renforcent passives et active (hero_progress.gd) sans dépasser +50 %.
const HEROES := {
	"flamme": {
		"faction": "aube", "name": "Maëlys Braisevive", "role": "Assaut",
		"alignment": "héroïque", "origin": "mage",
		"active": {
			"name": "Brasier", "description": "Concentre ses flammes en une frappe qui ouvre une brèche.",
			"recharge": {"max": 3, "initial": 3, "per_turn": 1},
			"effect": {"kind": "bonus_damage", "target": "enemy", "percent": 50},
		},
		"passives": [
			{"name": "Ardeur du foyer", "conditions": {}, "percent": {"attack": 10, "hp": 8}},
			{"name": "Brasier de veille", "conditions": {"role": "mage"}, "percent": {"attack": 4, "hp": 4}},
		],
		"chara_design": {
			"silhouette": "Petite taille, épaules larges, bassin ramassé. Deux pans de manteau courts forment un V qui s’ouvre quand elle bondit.",
			"outfit": "Manteau de pompier en laine claire, parements brûlés, tablier de cuir fendu et gros gants à coutures apparentes.",
			"palette": "Ivoire et ardoise pour les grandes masses, ocre chaud aux coutures et orange braise aux poignets.",
			"posture": "Pieds écartés, buste vers l’avant et main ouverte à hauteur de hanche, comme devant un foyer à surveiller.",
			"features": "Sourcil gauche roussi, cheveux noirs tondus aux tempes et pince de foyer en cuivre bosselé à la ceinture.",
			"personality": "Impulsive au départ, minutieuse dès qu’il faut protéger quelqu’un. Compte à voix haute les personnes sorties d’un lieu dangereux.",
			"quote": "Reculez de trois pas. Je garde la porte ouverte.",
		},
	},
	"runes": {
		"faction": "aube", "name": "Orren Scriptorune", "role": "Barrière",
		"alignment": "héroïque", "origin": "mage",
		"active": {
			"name": "Rempart runique", "description": "Trace devant ses alliés une barrière qui tient jusqu’à épuisement.",
			"recharge": {"max": 4, "initial": 4, "per_turn": 1},
			"effect": {"kind": "barrier", "target": "allies", "percent": 15},
		},
		"passives": [
			{"name": "Runes de garde", "conditions": {}, "percent": {"hp": 10, "attack": 8}},
			{"name": "Ligne gravée", "conditions": {"role": "ligne"}, "percent": {"shield": 25, "hp": 8}},
		],
		"chara_design": {
			"silhouette": "Grand personnage rectangulaire, nuque droite et épaules étroites. Un étui à tablettes porté en travers casse l’axe vertical.",
			"outfit": "Redingote d’archiviste en feutre, surmanches de travail et bottes claires marquées par les échafaudages de la cité.",
			"palette": "Bleu ardoise, gris calcaire et ivoire de craie. Filets ambre aux motifs qui s’allument lorsqu’il trace une rune.",
			"posture": "Talons joints au repos. Ouvre lentement sa paume devant lui et cale le coude contre les côtes avant de tracer.",
			"features": "Monocle carré attaché par un lacet, doigts blanchis à la craie et tablette dont un coin porte le nom de son premier apprenti.",
			"personality": "Méticuleux et pince-sans-rire. Relit toujours les noms des gardes sur un registre, surtout ceux qu’il connaît déjà.",
			"quote": "Tenez la ligne jusqu’au dernier trait. Je m’occupe du reste.",
		},
	},
	"vie": {
		"faction": "aube", "name": "Liora Sèveclaire", "role": "Soin",
		"alignment": "héroïque", "origin": "mage",
		"active": {
			"name": "Sève vive", "description": "Rend des forces aux alliés par un réseau de racines lumineuses.",
			"recharge": {"max": 3, "initial": 3, "per_turn": 1},
			"effect": {"kind": "heal", "target": "allies", "percent": 20},
		},
		"passives": [
			{"name": "Sève partagée", "conditions": {}, "percent": {"hp": 10, "attack": 8}},
			{"name": "Pacte de ramure", "conditions": {"role": "creature"}, "percent": {"hp": 12}},
		],
		"chara_design": {
			"silhouette": "Grande et souple, avec une pèlerine ronde et une longue tresse ramenée sur une épaule. La sacoche aux graines élargit une hanche.",
			"outfit": "Tunique de lin rapiécée aux genoux, pèlerine tressée de joncs et sacoche d’herboriste contenant des tubes de semences numérotés.",
			"palette": "Vert sauge, lin écru et brun humide. Le bleu pâle des tubes ressort dans la lumière de la forêt.",
			"posture": "Fléchit les genoux quand on lui parle. Pour soigner, elle s’accroupit une main au sol, le regard à hauteur du blessé.",
			"features": "Mèche argentée dans la tresse, grelot de cerf enveloppé de tissu et carnet taché de suc à la ceinture.",
			"personality": "Patiente avec les animaux et franche avec les officiers. Demande aux nouveaux de lui apprendre le nom d’une plante de chez eux.",
			"quote": "Respire à mon rythme. Les racines viendront jusqu’à toi.",
		},
	},
	"agathe": {
		"faction": "aube", "name": "Agathe Cléclose", "role": "Discipline",
		"alignment": "méchant", "origin": "humain",
		"active": {
			"name": "Tour de clef", "description": "Abat la grille du préau entre les deux lignes et coupe la riposte.",
			"recharge": {"max": 4, "initial": 4, "per_turn": 1},
			"effect": {"kind": "interrupt_retaliation", "target": "enemy", "percent": 60},
		},
		"passives": [
			{"name": "Règlement du préau", "conditions": {}, "percent": {"attack": 8, "hp": 8}},
			{"name": "Consigne du seuil", "conditions": {"role": "ligne"}, "percent": {"defense": 20, "hp": 10}},
		],
		"chara_design": {
			"silhouette": "À soixante-huit ans, la préfète a le dos court et la nuque très droite. Sa cape en cloche lui donne la largeur d’une porte de dortoir.",
			"outfit": "Laine de drap vert bouteille, camail plissé à petits tuyaux et coiffe de lin amidonné. Un ruban de velours retient le trousseau contre sa poitrine pour qu’il ne tinte jamais.",
			"palette": "Vert de buis et lin crème. Le laiton poli par le pouce tranche sur les ombres bleues du drap.",
			"posture": "Écoute de trois quarts, paupières basses. Son index passe dans l’anneau des clefs pendant que le pouce choisit un panneton au toucher.",
			"features": "Nez busqué, plis en éventail à la tempe et petit grain de beauté sous la bouche. La plus grande clef a trois dents inégales, limées par ses soins.",
			"personality": "Née sans magie au-dessus de la loge, elle connaît chaque serrure de l’école. Elle a fait murer la sonnette du cachot pour pouvoir y oublier les élèves qui la contredisent.",
			"quote": "On vous entendait jusque dans la cour. Ici, vous pourrez crier.",
		},
	},
	"givre": {
		"faction": "cendres", "name": "Nérée Gelargent", "role": "Contrôle",
		"alignment": "méchant", "origin": "mage",
		"active": {
			"name": "Gel soudain", "description": "Fige l’ennemi pour interrompre sa riposte.",
			"recharge": {"max": 4, "initial": 4, "per_turn": 1},
			"effect": {"kind": "interrupt_retaliation", "target": "enemy", "percent": 40},
		},
		"passives": [
			{"name": "Souffle de givre", "conditions": {}, "percent": {"attack": 10, "hp": 12, "defense": 25}},
			{"name": "Sang-froid des forges", "conditions": {"tag": "magique"}, "percent": {"defense": 25, "shield": 50}},
		],
		"chara_design": {
			"silhouette": "Long manteau droit qui se resserre aux chevilles. Le col remonte d’un seul côté et laisse voir la mâchoire de l’autre.",
			"outfit": "Gabardine en laine anthracite, boutons en cuivre piqué et manche gauche renforcée de verre dépoli par plaques imbriquées.",
			"palette": "Noir de forge et cuivre terni, avec des gris neigeux sur la manche et un reflet bleu acier sur la peau.",
			"posture": "Se tient de biais, les coudes près du corps. Pendant un sort, seule la main gauche pivote, avec la lenteur d’une clef dans une serrure.",
			"features": "Sourcils argentés, lèvre brûlée par le froid et buée qui se dépose en cristaux sur son col avant tout geste.",
			"personality": "Traite chaque engagement comme une démonstration de maîtrise. Garde des dettes précises et accorde des faveurs pour les faire durer.",
			"quote": "Le premier qui bouge paie le prix.",
		},
	},
	"ombre": {
		"faction": "cendres", "name": "Sélène Pasdombre", "role": "Précision",
		"alignment": "ambigu", "origin": "mage",
		"active": {
			"name": "Frappe précise", "description": "Exploite une jointure et traverse la protection de la cible.",
			"recharge": {"max": 3, "initial": 3, "per_turn": 1},
			"effect": {"kind": "piercing_strike", "target": "enemy", "shield_bypass_percent": 100, "percent": 50},
		},
		"passives": [
			{"name": "Coup d’œil", "conditions": {}, "percent": {"attack": 10, "hp": 8}},
			{"name": "Œil des jointures", "conditions": {"role": "tireur"}, "percent": {"attack": 8, "efficiency": 30}},
		],
		"chara_design": {
			"silhouette": "Profil bas en diagonale, capuchon étroit et mantelet coupé au coude d’un côté. La grande botte arrière dessine un appui net.",
			"outfit": "Veste de laine doublée de suède pour étouffer le frottement, bottes souples dépareillées et sangles fermées par des boutons d’os.",
			"palette": "Prune noire, gris de cendre et brun de suède. Une fine touche de cuivre rouge au fermoir du col.",
			"posture": "Se cale sur le pied arrière, menton rentré. Quand elle parle, ses yeux continuent à chercher les sorties et les reflets.",
			"features": "Tresse rase au-dessus de l’oreille droite et petit miroir fendu monté dans la bague de l’index.",
			"personality": "Parle peu, retient les défauts de fabrication autant que les faiblesses des gens. Pardonne une erreur avouée sur-le-champ.",
			"quote": "J’ai repéré la jointure. Fais-le se tourner.",
		},
	},
	"silve": {
		"faction": "cendres", "name": "Silve Contrepoids", "role": "Porte-pavois",
		"alignment": "héroïque", "origin": "humain",
		"active": {
			"name": "Mise en appui", "description": "Cale son grand pavois pour abriter les premiers rangs.",
			"recharge": {"max": 4, "initial": 4, "per_turn": 1},
			"effect": {"kind": "barrier", "target": "allies", "percent": 18},
		},
		"passives": [
			{"name": "Abri du pavois", "conditions": {}, "percent": {"hp": 10, "attack": 8}},
			{"name": "Dos au pavois", "conditions": {"role": "ligne"}, "percent": {"shield": 25, "hp": 8}},
		],
		"chara_design": {
			"silhouette": "Ancien porteur de four de cinquante ans, torse large et cou rentré. Son pavois voûté lui arrive à l’oreille, comme un second dos.",
			"outfit": "Un bourrelet de laine protège son crâne ras. Sur sa cotte prune, des épaulières matelassées portent la marque des sangles de levage.",
			"palette": "Prune de mûre et fer bleui, parements lie-de-vin. L’anse de laiton du bouclier a pris la couleur du miel là où la main la frotte.",
			"posture": "Prend tout le poids sur une épaule. La main libre reste à plat sur le bord du pavois pour sentir les chocs à travers le métal.",
			"features": "Arête du nez cassée, barbe poivre et sel en fer à cheval. Une plaque de four rivetée, cabossée en croissant, lui sert encore de bouclier.",
			"personality": "Sans le moindre don, il s’est engagé au Pacte pour accompagner les apprentis de la fonderie. Il siffle l’air de la pause quand un novice a peur de sortir de son abri.",
			"quote": "Si tu vois mes bottes, tu es encore à couvert.",
		},
	},
	"izel": {
		"faction": "cendres", "name": "Izel Lieverre", "role": "Maîtresse des potions",
		"alignment": "ambigu", "origin": "mage",
		"active": {
			"name": "Goutte double", "description": "Sa liqueur de greffe referme les plaies de la troupe.",
			"recharge": {"max": 3, "initial": 3, "per_turn": 1},
			"effect": {"kind": "heal", "target": "allies", "percent": 20},
		},
		"passives": [
			{"name": "Peau de lie", "conditions": {}, "percent": {"hp": 10, "attack": 8}},
			{"name": "Liqueur de greffe", "conditions": {"role": "mage"}, "percent": {"hp": 12, "attack": 5}},
		],
		"chara_design": {
			"silhouette": "À peine sortie du rang des élèves, elle est longue et osseuse. Ses cheveux noirs dessinent un croissant au-dessus d’un col aussi raide qu’un cornet de laboratoire.",
			"outfit": "Robe d’étude aubergine à manches pagode, plastron de toile lavée à la cendre. Les plis intérieurs dissimulent les poches où refroidissent ses éprouvettes.",
			"palette": "Violet d’encre, blanc de cendre et peau cuivrée. Un vert de céleri presque jaune traverse les deux ventres de la fiole.",
			"posture": "Tête inclinée vers le ménisque, elle porte la fiole devant son œil. Le petit doigt écarté sert de contrepoids aux autres doigts.",
			"features": "Une mèche blanche suit sa raie en arc. Sa fiole jumelle tient deux liquides séparés jusqu’au dernier renversement du poignet.",
			"personality": "Elle goûte toutes ses préparations avant de les distribuer, mais omet volontiers de dire quels souvenirs lui confient ensuite les fiévreux.",
			"quote": "Bois le côté clair. Garde le rêve pour moi.",
		},
	},
	"constance": {
		"faction": "humains", "name": "Constance Delorme", "role": "Commandement",
		"alignment": "héroïque", "origin": "humain",
		"active": {
			"name": "Ralliement au fanion", "description": "Rassemble le régiment autour du fanion et lui rend du moral.",
			"recharge": {"max": 3, "initial": 3, "per_turn": 1},
			"effect": {"kind": "restore_morale", "target": "allies", "amount": 16},
		},
		"passives": [
			{"name": "Ordre du fanion", "conditions": {}, "percent": {"attack": 10, "hp": 10}},
			{"name": "Rangs serrés", "conditions": {"role": "ligne", "faction": "humains"}, "percent": {"defense": 15, "hp": 8}},
		],
		"chara_design": {
			"silhouette": "Buste carré, taille haute et pans de capote qui dessinent deux verticales. Le képi bas laisse dépasser une boucle de cheveux.",
			"outfit": "Capote bleu nuit à brandebourgs usés, pantalon de berger repris aux genoux et baudrier de messagère garni de dépêches pliées.",
			"palette": "Bleu de Prusse et gris laine, laiton mat sur les attaches. Passepoil garance assorti au fanion triangulaire.",
			"posture": "Dos droit et tête tournée vers le dernier rang. Lève le fanion paume vers la troupe, à hauteur des visages.",
			"features": "Deux doigts raidis par une ancienne gelure et fanion repris au fil blanc avec les initiales de son premier régiment.",
			"personality": "Retient le prénom des recrues et garde un ordre de repli dans sa poche. Lit elle-même les lettres aux familles qui l’ont demandé.",
			"quote": "Au fanion. Prenez le bras de votre voisin.",
		},
	},
	"bastien": {
		"faction": "humains", "name": "Bastien Rivet", "role": "Artillerie",
		"alignment": "héroïque", "origin": "humain",
		"active": {
			"name": "Salve réglée", "description": "Fait tirer la batterie sur une cible repérée depuis son poste d’observation.",
			"recharge": {"max": 4, "initial": 4, "per_turn": 1},
			"effect": {"kind": "bonus_damage", "target": "enemy", "percent": 50},
		},
		"passives": [
			{"name": "Œil du contremaître", "conditions": {}, "percent": {"attack": 10, "hp": 8}},
			{"name": "Service de batterie", "conditions": {"role": "artillerie"}, "percent": {"attack": 12}},
		],
		"chara_design": {
			"silhouette": "Trapue, avec les coudes qui dépassent d’une veste courte. Une longue-vue dans son étui dépasse de l’épaule en diagonale.",
			"outfit": "Veste de mécanicien sous une vareuse déboutonnée, tablier de toile roulé à la ceinture et bottes noircies de graisse.",
			"palette": "Brun suie et bleu pétrole, métal brossé et cuir ocre. Le dessous de la visière réchauffe le visage d’un reflet rouille.",
			"posture": "S’accoude au premier parapet venu pour observer. Remet son poids sur les talons et baisse la voix quand il donne un ordre.",
			"features": "Une oreille encochée, visière tordue et montre à gousset fendue qu’il remonte avec une clef d’atelier.",
			"personality": "Ancien contremaître, il enseigne volontiers aux plus jeunes. Passe après tout le monde au repas pour s’assurer qu’aucun servant ne manque.",
			"quote": "Je l’ai en vue. Attendez mon signal.",
		},
	},
	"aubin": {
		"faction": "humains", "name": "Aubin Taillepart", "role": "Intendance",
		"alignment": "méchant", "origin": "humain",
		"active": {
			"name": "Part du prévôt", "description": "Fait avancer la ligne par une distribution de rations sous son sceau.",
			"recharge": {"max": 4, "initial": 4, "per_turn": 1},
			"effect": {"kind": "restore_morale", "target": "allies", "amount": 22},
		},
		"passives": [
			{"name": "Poids de la taxe", "conditions": {}, "percent": {"attack": 8, "hp": 8}},
			{"name": "Rations sous sceau", "conditions": {"role": "cavalerie"}, "percent": {"hp": 10, "attack": 5}},
		],
		"chara_design": {
			"silhouette": "Très grand, sec comme un compas, il semble encore gagner une tête sous son chapeau tuyau. Le livre pressé contre sa poitrine lui donne un flanc carré.",
			"outfit": "Redingote de drap tabac, gilet rayé, haut col de papier et gants beurre frais. Une chaînette courte relie son cachet au dernier bouton de son gilet.",
			"palette": "Bruns de tabac et noir d’encre. Le col blanc découpe le profil. Une tache de cire vermillon arrête le regard au coin du registre.",
			"posture": "De profil devant la file de rationnement, il tient son livre à la verticale et suspend le cachet juste au-dessus du papier.",
			"features": "Favoris en pattes de lièvre, oreille décollée, feutre haut à bord plat. Le cachet de cuivre imprime sur chaque reçu un épi coupé en deux.",
			"personality": "Cet intendant sans magie fait disparaître une mesure de grain par sac au nom des Royaumes. Il facture même aux veuves le papier de leur demande de secours.",
			"quote": "Le reçu est gratuit. C’est la signature qui se paie.",
		},
	},
	"ysee": {
		"faction": "humains", "name": "Ysée Courteplume", "role": "Liaison nocturne",
		"alignment": "héroïque", "origin": "humain",
		"active": {
			"name": "Passe de nuit", "description": "Au rappel de sa chouette, les tireurs contournent les boucliers adverses.",
			"recharge": {"max": 3, "initial": 3, "per_turn": 1},
			"effect": {"kind": "piercing_strike", "target": "enemy", "shield_bypass_percent": 75, "percent": 50},
		},
		"passives": [
			{"name": "Courrier de nuit", "conditions": {}, "percent": {"attack": 10, "hp": 8}},
			{"name": "Relais d’affût", "conditions": {"role": "tireur"}, "percent": {"attack": 5, "hp": 5}},
		],
		"chara_design": {
			"silhouette": "Petite postière aux bras ronds, le menton haut pour voir par-dessus sa chouette. Une casquette molle descend en oblique sur ses boucles rousses.",
			"outfit": "Paletot de velours côtelé, foulard à carreaux et manchette de fauconnière cousue dans un vieux sac postal. La poche à dépêches ferme par un bouton de corne.",
			"palette": "Ocre de poste, indigo délavé et brun roux. Le disque facial ivoire de la chouette reprend la lumière du foulard.",
			"posture": "Avant-bras levé en perchoir, l’autre main abritant les serres. Ses yeux suivent le regard de l’oiseau avant de se porter sur le chemin.",
			"features": "Joues semées de rousseur, visière en croissant et petite chouette à face de cœur. Un tube à messages pend au lacet de cuir.",
			"personality": "Sans pouvoirs, elle assure la malle entre les gares des Royaumes et les volières des écoles. Elle porte les lettres des renvoyés aussi soigneusement que les plis des recteurs.",
			"quote": "Deux coups de bec pour le courrier. Trois si tu veux rentrer.",
		},
	},
}

# Identifiants de terrain partagés avec la carte. Chaque valeur est une liste
# ordonnée de modificateurs. Une zone absente ne donne aucun bonus.
const TERRAIN_MODIFIERS := {
	"foret": [
		{"conditions": {"tag": "magique"}, "percent": {"attack": 25}},
	],
	"lande": [
		{"conditions": {"faction": "cendres", "tag": "magique"}, "flat": {"initiative": 2}},
	],
	"colline": [
		{"conditions": {"role": "artillerie"}, "percent": {"attack": 15}},
	],
}
