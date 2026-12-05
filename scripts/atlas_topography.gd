extends RefCounted
## Le fond peint est échantillonné depuis le catalogue de terrain utilisé par les ordres.
const Map = preload("res://scripts/territory_map.gd")
const RADIUS := 120
const PROFILE := {
	"eau":Color(.08,1.0,0,.22),"foret":Color(.41,0,1.0,.38),"plaine":Color(.30,0,.09,.58),
	"colline":Color(.60,0,.25,.48),"montagne":Color(.91,0,.14,.42),"lande":Color(.38,0,.08,.91)}
static var texture: ImageTexture
static var river_mask: ImageTexture
static var _paths := {}
# Géographie peinte dans texture : ses exceptions de terrain changent quelques cases.
static var _painted := ""

static func profile() -> ImageTexture:
	if texture != null and _painted == Map.active:
		return texture
	_painted = Map.active
	var side := RADIUS*2+1
	var pixels := Image.create_empty(side,side,false,Image.FORMAT_RGBA8)
	var stream:=Image.create_empty(side,side,false,Image.FORMAT_L8)
	var exterior:=FastNoiseLite.new()
	exterior.seed=90413
	exterior.noise_type=FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	exterior.frequency=.044
	exterior.fractal_octaves=3
	for r in range(-RADIUS,RADIUS+1):
		for q in range(-RADIUS,RADIUS+1):
			var cell:=Vector2i(q,r)
			var radius:=Map.distance(cell)
			var color:Color
			if radius<=Map.RADIUS:
				color=PROFILE[Map.terrain(cell)]
				if Map.is_river(cell): stream.set_pixel(q+RADIUS,r+RADIUS,Color.WHITE)
			else:
				var p:=Vector2(q+r*.5,r*.86)
				var coast:=exterior.get_noise_2dv(p)
				var spine:=exterior.get_noise_2dv(p*1.67+Vector2(45,76))
				var hill:=smoothstep(-.32,.56,spine)
				color=Color(.20+hill*.68,1.0-smoothstep(-.12,.11,coast),smoothstep(-.24,.37,coast+spine*.4),.4+spine*.47)
				if radius<Map.RADIUS+6:
					var edge:=Vector2(cell)*Map.RADIUS/float(radius)
					var inside:=Vector2i(edge.round())
					if Map.distance(inside)>Map.RADIUS:
						inside=Vector2i((edge*.974).round())
					color=(PROFILE[Map.terrain(inside)] as Color).lerp(color,smoothstep(.0,5.0,radius-Map.RADIUS))
			pixels.set_pixel(q+RADIUS,r+RADIUS,color)
	texture = ImageTexture.create_from_image(pixels)
	river_mask=ImageTexture.create_from_image(stream)
	return texture

static func route(a: Vector2i, b: Vector2i) -> Array:
	var key := "%s/%s"%[a,b]
	if _paths.has(key):
		return _paths[key]
	var frontier: Array[Vector2i] = [a]
	var previous := {a:a}
	var cursor := 0
	while cursor < frontier.size() and not previous.has(b):
		var cell := frontier[cursor]
		cursor += 1
		for delta: Vector2i in Map.NEIGHBORS:
			var next := cell+delta
			if previous.has(next) or Map.distance(next)>Map.RADIUS or Map.terrain(next)=="eau":
				continue
			previous[next]=cell
			frontier.append(next)
	var path: Array[Vector2i] = []
	if previous.has(b):
		var next := b
		while next != a:
			path.push_front(next)
			next=previous[next]
		path.push_front(a)
	_paths[key]=path
	return path

static func city_routes(ids: Array) -> Array:
	var ordered := ids.duplicate()
	ordered.sort()
	if ordered.is_empty():
		return []
	var joined := [ordered.pop_front()]
	var output := []
	while not ordered.is_empty():
		var length := 10000
		var end := ""
		var origin := ""
		for a: String in joined:
			for b: String in ordered:
				var d := Map.distance(Map.coordinates(a),Map.coordinates(b))
				if d<length:
					length=d
					origin=a
					end=b
		var path := route(Map.coordinates(origin),Map.coordinates(end))
		if path.size()>1:
			output.append(path)
		ordered.erase(end)
		joined.append(end)
	return output
