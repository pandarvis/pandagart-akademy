extends RefCounted
## Artefacts de héros et armes de groupe, payés en essences du catalogue de recherches.

const RARITIES := {"rare": "Rare", "epique": "Épique", "legendaire": "Légendaire"}

# Une faction indiquée réserve l’objet aux héros ou unités de cette faction.
# Sans faction, la compatibilité des armes reste définie par leurs types d’unité.
const ARTIFACTS := {
	"sceau_des_lanternes": {
		"name": "Sceau des Lanternes",
		"description": "Taillé dans le vitrail d’une ancienne tour de garde, le sceau vacille au passage d’un sort.",
		"rarity": "rare", "faction": "aube", "cost": {"ambre_de_lisiere": 15, "givre_de_scories": 9},
		"modifier": {"conditions": {"tag": "magique"}, "flat": {"shield": 2}, "percent": {"attack": 10}},
	},
	"reliquaire_des_scories": {
		"name": "Reliquaire des scories",
		"description": "Ce coffret de fer noir garde une braise qui durcit les protections des sorciers de Cendrecime.",
		"rarity": "epique", "faction": "cendres", "cost": {"givre_de_scories": 22},
		"modifier": {"conditions": {"tag": "magique"}, "flat": {"defense": 2, "shield": 3}},
	},
	"fanion_de_cuivre": {
		"name": "Fanion de cuivre",
		"description": "Les officiers des royaumes humains rallient leurs files sous ce fanion brodé de fil de cuivre.",
		"rarity": "rare", "faction": "humains", "cost": {"foudre_de_veine": 22},
		"modifier": {"conditions": {"role": "ligne"}, "flat": {"defense": 2, "initiative": 2}},
	},
	"montre_des_passes": {
		"name": "Montre des passes",
		"description": "Son aiguille tremble un battement avant le premier mouvement de la troupe adverse.",
		"rarity": "epique", "cost": {"foudre_de_veine": 15, "ambre_de_lisiere": 8},
		"modifier": {"flat": {"initiative": 3}},
	},
	"vitrail_des_serments": {
		"name": "Vitrail des serments",
		"description": "Les compagnies qui jurent devant cette rosace de poche voient ses reflets se fixer à leurs boucliers.",
		"rarity": "legendaire", "cost": {"ambre_de_lisiere": 16, "givre_de_scories": 16},
		"modifier": {"flat": {"shield": 3}, "percent": {"defense": 8}},
	},
	"cuirasse_des_trois_veines": {
		"name": "Cuirasse des trois veines",
		"description": "Trois filets d’essence courent dans les plaques que le héros porte en tête de colonne.",
		"rarity": "legendaire", "research": "trempe_des_trois_veines",
		"cost": {"herbes": 1800, "ambre_de_lisiere": 20, "givre_de_scories": 24, "foudre_de_veine": 12},
		"modifier": {"conditions": {"role": "ligne"}, "flat": {"shield": 5}, "percent": {"defense": 10}},
	},
	"etendard_des_compagnies": {
		"name": "Étendard des compagnies",
		"description": "Les capitaines guettent le lever de cette bannière avant de donner l’assaut.",
		"rarity": "legendaire", "research": "serment_des_compagnies",
		"cost": {"herbes": 2600, "cristaux": 1800, "ambre_de_lisiere": 26, "givre_de_scories": 18, "foudre_de_veine": 28},
		"modifier": {"flat": {"initiative": 3}, "percent": {"attack": 8}},
	},
}

const WEAPONS := {
	"prisme_ambre": {
		"name": "Prisme d’ambre",
		"description": "Serti au bout d’un bâton ou noué à une ramure, le prisme libère le trait dès le premier éclat.",
		"rarity": "rare", "faction": "aube", "cost": {"ambre_de_lisiere": 8},
		"units": ["arcaniste", "cerf_lanterne"],
		"modifier": {"flat": {"attack": 2, "initiative": 4}},
	},
	"lame_de_braise": {
		"name": "Lame de braise",
		"description": "Le fil de l’épée rougit au pied du pavois quand les légionnaires se mettent en marche.",
		"rarity": "rare", "faction": "cendres", "cost": {"givre_de_scories": 9},
		"units": ["legionnaire_cendres"],
		"modifier": {"flat": {"attack": 3, "shield": 1}},
	},
	"estoc_du_relais": {
		"name": "Estoc du relais",
		"description": "Les maîtres de poste équilibrent cette lame assez près de la garde pour parer au sortir d’un galop.",
		"rarity": "rare", "cost": {"ambre_de_lisiere": 5, "foudre_de_veine": 7},
		"units": ["garde", "fusilier", "dragon_monte"],
		"modifier": {"flat": {"attack": 2, "defense": 2}},
	},
	"arc_de_brume": {
		"name": "Arc de brume",
		"description": "Les éclaireurs tendent sa corde le soir, quand la brume se prend encore dans les branches.",
		"rarity": "epique", "faction": "aube", "cost": {"ambre_de_lisiere": 9, "givre_de_scories": 6},
		"units": ["eclaireur"],
		"modifier": {"flat": {"initiative": 3}, "percent": {"attack": 20}},
	},
	"obus_de_machefer": {
		"name": "Obus de mâchefer",
		"description": "Les batteries humaines mettent leurs abris à nu pour faire place aux lourds caissons de mâchefer.",
		"rarity": "legendaire", "faction": "humains", "cost": {"foudre_de_veine": 15, "givre_de_scories": 10},
		"units": ["artilleur"],
		"modifier": {"flat": {"attack": 8, "defense": -2, "initiative": -1}},
	},
}
