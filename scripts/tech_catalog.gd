extends RefCounted
## Ressources rares et recherches indexées par identifiants stables.

const ESSENCES := {
	"ambre_de_lisiere": {"name": "Ambre de lisière"},
	"givre_de_scories": {"name": "Givre de scories"},
	"foudre_de_veine": {"name": "Foudre de veine"},
}

# Durées en secondes. Les coûts mélangent les ressources de la cité et les
# essences. Les effets économiques décrivent un bonus de production de la cité.
# Les effets militaires suivent le format de army_stats.gd.
const TECHNOLOGIES := {
	"manoeuvres_de_place": {
		"name": "Manœuvres de la place",
		"description": "À l’aube, les recrues apprennent à fermer les rangs sur les pavés encore humides.",
		"branch": "militaire", "prerequisites": [],
		"cost": {"bois": 32, "ecus": 6}, "duration": 120,
		"military_effects": [{"conditions": {"role": "ligne"}, "flat": {"defense": 2}}],
	},
	"prismes_de_veille": {
		"name": "Prismes de veille",
		"description": "Sous les vitraux de Clairval, les mages apprennent à concentrer leur sort dans un éclat d’ambre.",
		"branch": "militaire", "prerequisites": ["manoeuvres_de_place"],
		"cost": {"cristaux": 8, "ambre_de_lisiere": 1}, "duration": 240,
		"military_effects": [{"conditions": {"faction": "aube", "tag": "magique"}, "flat": {"attack": 5}}],
	},
	"pavois_de_scories": {
		"name": "Pavois de scories",
		"description": "Les forgerons de Cendrecime trempent les pavois dans un lait de cendres qui durcit au premier choc.",
		"branch": "militaire", "prerequisites": ["manoeuvres_de_place"],
		"cost": {"pierre": 280, "fer": 45, "givre_de_scories": 6}, "duration": 14_400,
		"military_effects": [{"conditions": {"unit": "legionnaire_cendres"}, "flat": {"defense": 2, "shield": 3}}],
	},
	"signaux_de_lisiere": {
		"name": "Signaux de lisière",
		"description": "Un volet de lanterne levé au bon moment suffit à mettre les tireurs en joue.",
		"branch": "militaire", "prerequisites": ["manoeuvres_de_place"],
		"cost": {"bois": 180, "herbes": 80, "vivres": 100}, "duration": 3_600,
		"military_effects": [{"conditions": {"role": "tireur"}, "flat": {"initiative": 2}}],
	},
	"cadence_des_batteries": {
		"name": "Cadence des batteries",
		"description": "Les servants de batterie règlent chaque salve sur un battement de la montre du chef de pièce.",
		"branch": "militaire", "prerequisites": ["signaux_de_lisiere"],
		"cost": {"ecus": 360, "pierre": 240, "fer": 80, "foudre_de_veine": 8}, "duration": 21_600,
		"military_effects": [{"conditions": {"unit": "artilleur"}, "flat": {"initiative": 2}, "percent": {"attack": 10}}],
	},
	"remparts_de_vitrail": {
		"name": "Remparts de vitrail",
		"description": "Sur les écus des gardes, le tracé des grandes rosaces refoule les coups en gerbes de lumière.",
		"branch": "militaire", "prerequisites": ["prismes_de_veille", "taille_de_carriere"],
		"cost": {"pierre": 460, "cristaux": 100, "ambre_de_lisiere": 8}, "duration": 21_600,
		"military_effects": [{"conditions": {"unit": "garde"}, "flat": {"shield": 4}, "percent": {"defense": 10}}],
	},
	"sylviculture": {
		"name": "Sylviculture des futaies",
		"description": "Les forestiers marquent à la craie les arbres qui feront lever les prochaines pousses.",
		"branch": "economie", "prerequisites": [],
		"cost": {"bois": 22, "herbes": 12}, "duration": 90,
		"economic_effects": [{"resource": "bois", "percent": 10}],
	},
	"greffes_lunaires": {
		"name": "Greffes lunaires",
		"description": "Sous les cloches de la serre, les greffes de sauge reprennent à la lumière du premier croissant.",
		"branch": "economie", "prerequisites": ["sylviculture"],
		"cost": {"bois": 30, "herbes": 22}, "duration": 150,
		"economic_effects": [{"resource": "herbes", "percent": 12}],
	},
	"taille_de_carriere": {
		"name": "Taille de carrière",
		"description": "Les carriers fendent l’ardoise au fil de ses strates et remontent davantage de dalles entières.",
		"branch": "economie", "prerequisites": ["sylviculture"],
		"cost": {"bois": 130, "pierre": 75}, "duration": 3_600,
		"economic_effects": [{"resource": "pierre", "percent": 10}],
	},
	"distillation_des_prismes": {
		"name": "Distillation des prismes",
		"description": "Une pincée de givre de scories laisse les cristaux se déposer en grains clairs au fond de l’alambic.",
		"branch": "economie", "prerequisites": ["greffes_lunaires", "taille_de_carriere"],
		"cost": {"herbes": 250, "cristaux": 55, "givre_de_scories": 5}, "duration": 10_800,
		"economic_effects": [{"resource": "cristaux", "percent": 15}],
	},
	"registres_de_foire": {
		"name": "Registres de foire",
		"description": "Au comptoir de Clairval, un poids étalon et un registre commun abrègent les disputes de change.",
		"branch": "economie", "prerequisites": ["sylviculture"],
		"cost": {"bois": 160, "ecus": 65}, "duration": 3_600,
		"economic_effects": [{"resource": "ecus", "percent": 10}],
	},
	"chartes_des_bourgs": {
		"name": "Chartes des bourgs",
		"description": "Scellées au cuivre, les chartes répartissent les jours de coupe, de taille et de marché entre les bourgs.",
		"branch": "economie", "prerequisites": ["registres_de_foire", "distillation_des_prismes"],
		"cost": {"pierre": 330, "ecus": 250, "vivres": 200, "foudre_de_veine": 7}, "duration": 28_800,
		"economic_effects": [{"resource": "bois", "percent": 6}, {"resource": "pierre", "percent": 6},
			{"resource": "ecus", "percent": 8}],
	},
}
