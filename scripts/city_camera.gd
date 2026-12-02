extends RefCounted
## Physique des gestes de la cité (ville v2, lot 4), reprise de ville/prototype.gd.
##
## Le centre de la caméra glisse sur le sol (plan XZ). Pendant le contact, un dépassement des limites
## est freiné par une résistance progressive : il reste sous OVERSHOOT unités. Au lâcher, la vitesse
## mesurée pendant le glissement s’amortit (inertie), puis le centre revient doucement dans ses limites.
## « Réduire les animations » : aucune inertie, retour immédiat.

## Au-delà de ce déplacement (unités du canvas), un toucher n’est plus un tap.
const TAP_SLOP := 7.0
## Dépassement maximal des limites pendant le contact (unités du château).
const OVERSHOOT := 2.0
## Amortissement de la vitesse au lâcher (1/s) et freinage supplémentaire hors des limites.
const FRICTION := 5.3
const EDGE_FRICTION := 10.0
## Vitesse de retour dans les limites (1/s).
const RETURN_RATE := 14.0
## Vitesse maximale d’inertie, en largeurs d’écran par seconde.
const MAX_SPEED := 2.8
## Un lâcher plus de 100 ms après le dernier mouvement ne lance pas d’inertie.
const RELEASE_WINDOW_USEC := 100000
## Fourchette de durée retenue pour un échantillon de vitesse (s).
const SAMPLE_MIN := 0.012
const SAMPLE_MAX := 0.12
## En dessous de ces seuils, la caméra est au repos.
const REST_DISTANCE := 0.003
const REST_SPEED := 0.03

var velocity := Vector3.ZERO
## Un second doigt s’est posé pendant le geste : pas d’inertie au lâcher.
var multi_touch := false
var _last_sample_usec := 0


## Position affichée pour un centre « brut » qui suivrait exactement le doigt : à l’intérieur des
## limites, rien ne change ; au-delà, le dépassement est comprimé sous OVERSHOOT.
static func rubber(raw: Vector3, bounds: Rect2) -> Vector3:
	var inside := clamp_to(raw, bounds)
	var excess := Vector2(raw.x - inside.x, raw.z - inside.z)
	var length := excess.length()
	if length < 0.00001:
		return inside
	var kept := excess * (1.0 / (1.0 + length / OVERSHOOT))
	return Vector3(inside.x + kept.x, raw.y, inside.z + kept.y)


## Inverse de rubber() : le centre brut qui donne la position affichée (dépassement < OVERSHOOT).
static func unrubber(shown: Vector3, bounds: Rect2) -> Vector3:
	var inside := clamp_to(shown, bounds)
	var kept := Vector2(shown.x - inside.x, shown.z - inside.z)
	var length := minf(kept.length(), OVERSHOOT * 0.98)
	if length < 0.00001:
		return inside
	var excess := kept.normalized() * (length / (1.0 - length / OVERSHOOT))
	return Vector3(inside.x + excess.x, shown.y, inside.z + excess.y)


static func clamp_to(point: Vector3, bounds: Rect2) -> Vector3:
	return Vector3(clampf(point.x, bounds.position.x, bounds.end.x), point.y,
		clampf(point.z, bounds.position.y, bounds.end.y))


## Distance du centre à ses limites (0 à l’intérieur).
static func outside(point: Vector3, bounds: Rect2) -> float:
	var inside := clamp_to(point, bounds)
	return Vector2(point.x - inside.x, point.z - inside.z).length()


func begin(now_usec: int) -> void:
	velocity = Vector3.ZERO
	multi_touch = false
	_last_sample_usec = now_usec


## Un second doigt rejoint le geste : il devient un pincement, sans inertie au lâcher.
func join_finger() -> void:
	multi_touch = true
	velocity = Vector3.ZERO


## Échantillonne la vitesse d’un déplacement du centre (unités du château) pendant le glissement.
func track(moved: Vector3, width: float, now_usec: int, moving: bool) -> void:
	var elapsed := clampf((now_usec - _last_sample_usec) * 0.000001, SAMPLE_MIN, SAMPLE_MAX)
	_last_sample_usec = now_usec
	if multi_touch or not moving:
		velocity = Vector3.ZERO
		return
	var sample := (Vector3(moved.x, 0, moved.z) / elapsed).limit_length(width * MAX_SPEED)
	velocity = velocity.lerp(sample, 0.65)


## Au lâcher, l’inertie ne part que d’un glissement d’un doigt encore en mouvement.
func release(now_usec: int, moving: bool) -> void:
	if multi_touch or not moving or now_usec - _last_sample_usec > RELEASE_WINDOW_USEC:
		velocity = Vector3.ZERO


func stop() -> void:
	velocity = Vector3.ZERO


## Fait avancer le centre après le lâcher : inertie amortie, puis retour doux dans les limites.
func coast(center: Vector3, delta: float, bounds: Rect2, moving: bool) -> Vector3:
	var target := clamp_to(center, bounds)
	if not moving:
		velocity = Vector3.ZERO
		return target
	var next := center + velocity * delta
	velocity *= exp(-FRICTION * delta)
	var inside := clamp_to(next, bounds)
	if not next.is_equal_approx(inside):
		next = next.lerp(inside, 1.0 - exp(-RETURN_RATE * delta))
		velocity *= exp(-EDGE_FRICTION * delta)
	if velocity.length() < REST_SPEED:
		velocity = Vector3.ZERO
		if outside(next, bounds) < REST_DISTANCE:
			next = clamp_to(next, bounds)
	return next


## La caméra n’a plus rien à faire : pas de vitesse et le centre est dans ses limites.
func at_rest(center: Vector3, bounds: Rect2) -> bool:
	return velocity == Vector3.ZERO and outside(center, bounds) <= 0.0
