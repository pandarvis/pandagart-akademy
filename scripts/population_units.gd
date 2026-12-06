extends RefCounted

## Un pas historique de croissance représente mille personnes.
const COHORT := 1_000
const STAFFING_STEP := 500


static func resource_scale(resource: String) -> int:
	return COHORT if resource == "vivres" else 1


static func departures(population: int, ratio: float) -> int:
	return maxi(1, ceili(float(population) / COHORT * ratio)) * COHORT
