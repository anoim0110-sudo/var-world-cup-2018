extends RefCounted
# Объединяет неподвижные детали с одним материалом в один меш (один draw call).

var _tools: Dictionary = {}


func add(mesh: Mesh, xform: Transform3D, material: Material) -> void:
	if not _tools.has(material):
		var new_tool := SurfaceTool.new()
		new_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		_tools[material] = new_tool
	var tool: SurfaceTool = _tools[material]
	tool.append_from(mesh, 0, xform)


func box(pos: Vector3, size: Vector3, material: Material, rot: Vector3 = Vector3.ZERO) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	add(mesh, Transform3D(Basis.from_euler(rot), pos), material)


# Балка между двумя точками.
func beam(a: Vector3, b: Vector3, thickness: float, material: Material) -> void:
	var dir: Vector3 = b - a
	var mesh := BoxMesh.new()
	mesh.size = Vector3(thickness, thickness, dir.length())
	var up: Vector3 = Vector3.UP if absf(dir.normalized().y) < 0.99 else Vector3.RIGHT
	add(mesh, Transform3D(Basis.looking_at(dir.normalized(), up), (a + b) * 0.5), material)


func commit(parent: Node3D, layer: int = 1) -> void:
	for material: Material in _tools:
		var tool: SurfaceTool = _tools[material]
		var instance := MeshInstance3D.new()
		instance.mesh = tool.commit()
		instance.material_override = material
		instance.layers = layer
		parent.add_child(instance)
	_tools.clear()
