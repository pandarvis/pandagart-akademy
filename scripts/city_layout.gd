extends RefCounted
## Fixed city plan. Progression only changes which parts of this plan can be seen and built.

const SPACING := Vector3(1.16, 1.0, 1.18)
const GROUND_SPACING := Vector2(SPACING.x, SPACING.z)
const CLEARING_SPACING := Vector4(SPACING.x, SPACING.z, SPACING.x, SPACING.z)

const SITES := {
	"academie": {"position": Vector3(-0.42, 0.11, -5.02) * SPACING, "size": 2.35},
	"atelier": {"position": Vector3(1.45, -0.01, 2.38) * SPACING, "size": 1.8},
	"futaie": {"position": Vector3(-6.75, -0.09, 2.27) * SPACING, "size": 1.55},
	"serre": {"position": Vector3(6.02, -0.10, 4.21) * SPACING, "size": 1.50},
	"clos": {"position": Vector3(4.48, -0.13, 5.46) * SPACING, "size": 0.85, "clearing": Vector2(1.65, 1.65)},
	"belvedere": {"position": Vector3(2.13, -0.02, -2.64) * SPACING, "size": 0.85, "clearing": Vector2(2.06, 2.21)},
	"porte": {"position": Vector3(-2.84, -0.035, -3.09) * SPACING, "size": 0.85, "clearing": Vector2(1.76, 2.10)},
	"rives": {"position": Vector3(-6.29, -0.13, -1.46) * SPACING, "size": 0.85, "clearing": Vector2(2.45, 2.85)},
	"halles": {"position": Vector3(2.66, -0.09, 0.29) * SPACING, "size": 0.85, "clearing": Vector2(1.94, 1.91)},
	"remparts": {"position": Vector3(2.69, 0.015, -5.52) * SPACING, "size": 0.85, "clearing": Vector2(1.87, 2.33)},
	"estacade": {"position": Vector3(-5.68, -0.13, 4.21) * SPACING, "size": 0.85, "clearing": Vector2(2.30, 2.30)},
	"bosquet": {"position": Vector3(-2.86, -0.08, -1.08) * SPACING, "size": 0.85, "clearing": Vector2(1.72, 1.78)},
	"coteau": {"position": Vector3(5.91, -0.15, -3.76) * SPACING, "size": 0.85, "clearing": Vector2(2.83, 2.57)},
	"hauts": {"position": Vector3(-3.16, -0.09, 1.01) * SPACING, "size": 0.85, "clearing": Vector2(1.73, 1.64)},
	"tours": {"position": Vector3(2.62, -0.13, 4.49) * SPACING, "size": 0.85, "clearing": Vector2(1.70, 1.60)},
}

const HOME_CLEARINGS := [
	Vector4(-0.89, -7.75, 3.85, 4.68),
	Vector4(-0.12, -1.94, 2.93, 3.32),
	Vector4(-0.24, 2.63, 3.06, 2.54),
	Vector4(-3.31, 2.06, 1.72, 1.21),
	Vector4(-5.05, 2.35, 1.87, 1.07),
	Vector4(-6.85, 2.35, 1.73, 1.79),
	Vector4(2.45, 5.42, 1.76, 1.22),
	Vector4(4.40, 5.64, 1.93, 1.47),
	Vector4(6.19, 4.20, 1.92, 2.25),
]
const SQUARE := Vector3(-0.31, 0.008, 0.10)
const MAIN_STREET := [
	Vector3(-0.42, 0.13, -3.14), Vector3(-0.63, 0.02, -1.92), Vector3(-1.30, 0.04, -0.44),
	Vector3(-0.95, 0.04, 0.84), Vector3(-0.46, 0.02, 1.63), Vector3(0.12, 0.015, 2.92),
	Vector3(0.08, -0.04, 4.28), Vector3(0.43, -0.10, 5.64),
]
const TOWN_STREETS := [
	[MAIN_STREET[1], Vector3(-1.65, -0.02, -2.14), Vector3(-2.84, -0.035, -3.09)],
	[Vector3(-1.65, -0.02, -2.14), Vector3(-2.86, -0.06, -1.32)],
	[MAIN_STREET[1], Vector3(0.66, -0.04, -2.02), Vector3(2.16, -0.02, -2.25), Vector3(2.69, 0.025, -5.52)],
	[Vector3(0.45, -0.05, -0.88), Vector3(1.50, -0.07, -0.49), Vector3(2.66, -0.09, 0.30)],
	[Vector3(-1.43, -0.06, 1.02), Vector3(-2.40, -0.06, 1.46), Vector3(-3.16, -0.08, 1.10)],
	[MAIN_STREET[5], Vector3(1.16, 0.02, 3.19)],
	[MAIN_STREET[7], Vector3(1.70, -0.12, 5.45), Vector3(2.62, -0.12, 4.70)],
]
const WOODS_CROSSING := [Vector3(-4.26, -0.08, 2.12), Vector3(-5.04, -0.09, 2.28)]
const GARDEN_CROSSING := [Vector3(3.18, -0.12, 5.43), Vector3(4.04, -0.10, 5.52)]
const COUNTRY_LANES := [
	[Vector3(-2.40, -0.06, 1.46), Vector3(-3.39, -0.08, 2.04), WOODS_CROSSING[0]],
	[WOODS_CROSSING[1], Vector3(-6.10, -0.08, 2.80), Vector3(-6.70, -0.08, 2.27)],
	[Vector3(-6.10, -0.08, 2.80), Vector3(-5.70, -0.12, 4.21)],
	[Vector3(-6.10, -0.08, 2.80), Vector3(-6.01, -0.09, 0.38), Vector3(-6.20, -0.12, -1.34)],
	[Vector3(1.70, -0.12, 5.45), GARDEN_CROSSING[0]],
	[GARDEN_CROSSING[1], Vector3(4.72, -0.12, 5.72), Vector3(6.09, -0.08, 5.00), Vector3(6.02, -0.08, 4.21)],
	[Vector3(2.66, -0.09, 0.30), Vector3(3.93, -0.12, -0.43), Vector3(4.90, -0.12, -1.31),
		Vector3(5.52, -0.14, -2.44), Vector3(5.87, -0.14, -3.64)],
]
