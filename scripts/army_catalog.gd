extends RefCounted
## Référentiel d’armée indépendant de la scène, indexé par identifiants stables.

const FACTIONS := {
	"aube": {"name": "Cercle de l’Aube", "description": "Les académies de Clairval protègent les bourgs alliés et leurs bois enchantés."},
	"cendres": {"name": "Pacte des Cendres", "description": "Les sorciers de Cendrecime convoitent les gisements rares et lient des créatures à leurs forges."},
	"humains": {"name": "Royaumes humains", "description": "Les cités humaines du XIXe siècle s’appuient sur leurs régiments, leurs chevaux et leur industrie."},
}

const STAT_KEYS := ["attack", "defense", "shield", "hp", "morale", "initiative", "efficiency"]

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
}

# Une jauge pleine rend l’active disponible. Son usage vide sa jauge, puis la
# recharge se mesure en points par tour. Les effets actifs sont des données.
# Les passives partagent le format des modificateurs décrit dans army_stats.gd.
const HEROES := {
	"flamme": {
		"faction": "aube", "name": "Maëlys Braisevive", "role": "Assaut",
		"active": {
			"name": "Brasier", "description": "Concentre ses flammes en une frappe qui ouvre une brèche.",
			"recharge": {"max": 3, "initial": 3, "per_turn": 1},
			"effect": {"kind": "bonus_damage", "target": "enemy", "amount": 14},
		},
		"passives": [
			{"name": "Brasier de veille", "conditions": {"role": "mage"}, "flat": {"attack": 3}},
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
		"active": {
			"name": "Rempart runique", "description": "Trace devant ses alliés une barrière qui tient jusqu’à épuisement.",
			"recharge": {"max": 4, "initial": 4, "per_turn": 1},
			"effect": {"kind": "barrier", "target": "allies", "amount": 12},
		},
		"passives": [
			{"name": "Ligne gravée", "conditions": {"role": "ligne"}, "flat": {"shield": 2}},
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
		"active": {
			"name": "Sève vive", "description": "Rend des forces aux alliés par un réseau de racines lumineuses.",
			"recharge": {"max": 3, "initial": 3, "per_turn": 1},
			"effect": {"kind": "heal", "target": "allies", "amount": 16},
		},
		"passives": [
			{"name": "Pacte de ramure", "conditions": {"role": "creature"}, "percent": {"hp": 15}},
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
	"givre": {
		"faction": "cendres", "name": "Nérée Gelargent", "role": "Contrôle",
		"active": {
			"name": "Gel soudain", "description": "Fige l’ennemi pour interrompre sa riposte.",
			"recharge": {"max": 4, "initial": 4, "per_turn": 1},
			"effect": {"kind": "interrupt_retaliation", "target": "enemy"},
		},
		"passives": [
			{"name": "Sang-froid des forges", "conditions": {"tag": "magique"}, "flat": {"initiative": 3}},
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
		"active": {
			"name": "Frappe précise", "description": "Exploite une jointure et traverse la protection de la cible.",
			"recharge": {"max": 3, "initial": 3, "per_turn": 1},
			"effect": {"kind": "piercing_strike", "target": "enemy", "shield_bypass_percent": 100},
		},
		"passives": [
			{"name": "Œil des jointures", "conditions": {"role": "tireur"}, "flat": {"efficiency": 4}},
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
	"constance": {
		"faction": "humains", "name": "Constance Delorme", "role": "Commandement",
		"active": {
			"name": "Ralliement au fanion", "description": "Rassemble le régiment autour du fanion et lui rend du moral.",
			"recharge": {"max": 3, "initial": 3, "per_turn": 1},
			"effect": {"kind": "restore_morale", "target": "allies", "amount": 18},
		},
		"passives": [
			{"name": "Rangs serrés", "conditions": {"role": "ligne"}, "percent": {"defense": 15}},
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
		"active": {
			"name": "Salve réglée", "description": "Fait tirer la batterie sur une cible repérée depuis son poste d’observation.",
			"recharge": {"max": 4, "initial": 4, "per_turn": 1},
			"effect": {"kind": "bonus_damage", "target": "enemy", "amount": 12},
		},
		"passives": [
			{"name": "Service de batterie", "conditions": {"role": "artillerie"}, "flat": {"attack": 4}},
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
