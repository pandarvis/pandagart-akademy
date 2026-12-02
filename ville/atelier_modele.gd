extends "res://scripts/city_stage.gd"
## Primitives communes aux modèles de la cité. Après cuisson, la teinte est portée par le sommet.
var faceted_solids := {}

func _window_light(_root: Node3D, _pos: Vector3, _tint: String, _strength: float) -> void:
	pass

func _crystal(parent: Node3D, pos: Vector3, color: String, height: float) -> void:
	_cylinder(parent,pos,0.0,height*.37,height,color,5,true)

func _solid(parent: Node3D, pos: Vector3, dimensions: Vector3, color: String, facets: int, glow := false) -> MeshInstance3D:
	var sides := clampi(facets, 5, 9)
	if not faceted_solids.has(sides):
		var sphere := SphereMesh.new()
		sphere.radial_segments = sides
		sphere.rings = 2
		var faces := sphere.get_faces()
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in range(0, faces.size(), 3):
			var n := (faces[i+2]-faces[i]).cross(faces[i+1]-faces[i]).normalized()
			if n.is_zero_approx(): continue
			for j in 3:
				surface.set_normal(n)
				surface.add_vertex(faces[i+j])
		faceted_solids[sides] = surface.commit()
	var part := _mesh(parent,pos,faceted_solids[sides],color,glow)
	part.scale = dimensions
	return part

func _roof(root: Node3D, pos: Vector3, span: float, length: float, rise: float, roof: String, gable: String) -> void:
	super._roof(root,pos,span,length,rise,roof,gable)
	# Chaque ardoise offre une face et deux coins coupés au pureau.
	# Le lit inférieur foncé reste visible dans les joints. Aucun cube par tuile.
	var shades: Array[SurfaceTool] = []
	for i in 3:
		var surface := SurfaceTool.new()
		surface.begin(Mesh.PRIMITIVE_TRIANGLES)
		shades.append(surface)
	var rows := clampi(roundi(span/.42),2,5)
	var columns := clampi(roundi(length/.29),2,7)
	var half_span := span*.5
	for side: float in [-1,1]:
		var normal := Vector3(side*rise,half_span,0).normalized()
		for row in rows:
			var u := float(row)/rows
			var v := float(row+1)/rows
			var stagger := .5 if row%2 else 0.0
			for col in range(columns+1):
				var z0 := maxf(0,(col-stagger)/columns)*length-length*.5+.009
				var z1 := minf(1,(col+1-stagger)/columns)*length-length*.5-.009
				if z1-z0<.04: continue
				var high := Vector3(side*half_span*u,rise*(1-u),0)+normal*.052
				var low := Vector3(side*half_span*v,rise*(1-v),0)+normal*.067
				var bevel := (high-low)*.10
				var points := PackedVector3Array([high+Vector3.BACK*z0,high+Vector3.BACK*z1,
					low+bevel+Vector3.BACK*z1,low+Vector3.BACK*(z1-.028),
					low+Vector3.BACK*(z0+.028),low+bevel+Vector3.BACK*z0])
				var surface := shades[posmod(col+row*2+floori(col*.5)+int(side),3)]
				for j in range(1,5):
					var order := [0,j,j+1] if side<0 else [0,j+1,j]
					for k in order:
						surface.set_normal(normal)
						surface.add_vertex(points[k])
	for i in shades.size():
		var tile_color := Color(roof).lerp(Color("#9ba4b5"),.09+i*.095)
		_mesh(root,pos,shades[i].commit(),tile_color.to_html(false).insert(0,"#"),false)

