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

## Fond peint du profil actif. Le shader interpole ces couleurs entre les centres de
## trois cases voisines : deux terrains voisins se fondent sur une case.
## Historique et vallée v2 : au-delà du rayon, des terres et des mers imaginaires ;
## vallée v3 : la haute mer, à peine semée de rares îlots lointains.
static func profile() -> ImageTexture:
	if texture != null and _painted == Map.active:
		return texture
	_painted = Map.active
	_paths.clear()
	var limit := Map.radius()
	var open_sea := not Map.column_rivers()
	var side := RADIUS*2+1
	var pixels := Image.create_empty(side,side,false,Image.FORMAT_RGBA8)
	var stream:=Image.create_empty(side,side,false,Image.FORMAT_RGBA8)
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
			if radius<=limit:
				color=PROFILE[Map.terrain(cell)]
				if not open_sea:
					# Le ruban du shader suit le cours en colonne du relief commun.
					if Map.is_river(cell): stream.set_pixel(q+RADIUS,r+RADIUS,Color.WHITE)
				elif Map.is_river(cell):
					# Vallée v3 : la rivière est un ruban que le shader trace d’un côté de la
					# case à l’autre (r = 1, g = ses liaisons) ; le fond garde la terre des rives.
					color=_banks(cell)
					stream.set_pixel(q+RADIUS,r+RADIUS,Color(1.0,_links(cell)/63.0,0.0,1.0))
				elif color.g>.5:
					stream.set_pixel(q+RADIUS,r+RADIUS,Color(.5,0.0,0.0,1.0))
			else:
				var p:=Vector2(q+r*.5,r*.86)
				var coast:=exterior.get_noise_2dv(p)
				var spine:=exterior.get_noise_2dv(p*1.67+Vector2(45,76))
				var hill:=smoothstep(-.32,.56,spine)
				var shore:=smoothstep(.42,.52,coast) if open_sea else smoothstep(-.12,.11,coast)
				color=Color(.20+hill*.68,1.0-shore,smoothstep(-.24,.37,coast+spine*.4),.4+spine*.47)
				if radius<limit+6:
					var edge:=Vector2(cell)*limit/float(radius)
					var inside:=Vector2i(edge.round())
					if Map.distance(inside)>limit:
						inside=Vector2i((edge*.974).round())
					color=(PROFILE[Map.terrain(inside)] as Color).lerp(color,smoothstep(.0,5.0,radius-limit))
			pixels.set_pixel(q+RADIUS,r+RADIUS,color)
	if open_sea:
		pixels=_softened(pixels,limit)
	texture = ImageTexture.create_from_image(pixels)
	river_mask=ImageTexture.create_from_image(stream)
	return texture

## Couleur des rives d’une case de rivière : la moyenne de ses voisines de terre, avec
## un peu d’humidité (berge plus claire dans le shader, sans atteindre l’eau).
static func _banks(cell:Vector2i) -> Color:
	var sum:=Color(0,0,0,0)
	var count:=0
	for step:Vector2i in Map.NEIGHBORS:
		var ground:=Map.terrain(cell+step)
		if ground!="eau":
			sum+=PROFILE[ground]
			count+=1
	var color:Color=PROFILE["plaine"] if count==0 else sum/float(count)
	color.g=.3
	return color

## Vallée v3 : chaque case mêle moitié sa couleur, moitié celle de ses six voisines. Les
## lisières entre deux régions et la côte s’arrondissent ; l’intérieur d’une région ne
## change pas.
static func _softened(source:Image,limit:int) -> Image:
	var result:=source.duplicate() as Image
	for r in range(-limit-4,limit+5):
		for q in range(-limit-4,limit+5):
			var own:=source.get_pixel(q+RADIUS,r+RADIUS)
			var around:=Color(0,0,0,0)
			for step:Vector2i in Map.NEIGHBORS:
				around+=source.get_pixel(q+step.x+RADIUS,r+step.y+RADIUS)
			result.set_pixel(q+RADIUS,r+RADIUS,own.lerp(around/6.0,.5))
	return result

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

## Liaisons d’une case de rivière, un bit par direction de Map.NEIGHBORS : ses voisines de
## rivière, plus, au bout du cours, la première eau où elle se jette.
static func _links(cell:Vector2i) -> int:
	var bits:=0
	var rivers:=0
	for k in Map.NEIGHBORS.size():
		if Map.is_river(cell+Map.NEIGHBORS[k]):
			bits|=1<<k
			rivers+=1
	if rivers<=1:
		for k in Map.NEIGHBORS.size():
			var next:Vector2i=cell+Map.NEIGHBORS[k]
			if not Map.is_river(next) and Map.terrain(next)=="eau":
				bits|=1<<k
				break
	return bits
