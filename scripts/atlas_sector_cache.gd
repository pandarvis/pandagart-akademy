extends RefCounted
## Chaque secteur conserve ses commandes native canvas. Une caméra ne modifie que leur visibilité.
const Map = preload("res://scripts/territory_map.gd")
var batches:Dictionary={}
var shown:Dictionary={}

func clear() -> void:
	for rid:RID in batches.values():
		RenderingServer.free_rid(rid)
	batches.clear()
	shown.clear()

func display(parent:Node2D, cells:Array[Vector2i], detail:int, extent:int, paint:Callable) -> void:
	var next:={}
	for cell in cells:
		var key:=Vector3i(floori(float(cell.x)/extent),floori(float(cell.y)/extent),detail)
		if next.has(key): continue
		next[key]=true
		if shown.has(key): continue
		if batches.has(key):
			RenderingServer.canvas_item_set_visible(batches[key],true)
			continue
		var rid:=RenderingServer.canvas_item_create()
		batches[key]=rid
		RenderingServer.canvas_item_set_parent(rid,parent.get_canvas_item())
		RenderingServer.canvas_item_set_draw_behind_parent(rid,true)
		RenderingServer.canvas_item_set_use_parent_material(rid,true)
		var members:Array[Vector2i]=[]
		for r in range(key.y*extent,(key.y+1)*extent):
			for q in range(key.x*extent,(key.x+1)*extent):
				var tile:=Vector2i(q,r)
				if Map.distance(tile)<=Map.radius(): members.append(tile)
		paint.call(rid,members,detail)
	for key:Vector3i in shown:
		if not next.has(key): RenderingServer.canvas_item_set_visible(batches[key],false)
	shown=next
