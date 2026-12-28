extends RefCounted

const SKIN := ["c48f6d", "e0b295", "875839", "b67c5b"]
const HAIR := ["382922", "563724", "2c2424", "73503a"]
const CLOTH := ["526648", "665741", "435e70", "83513c"]
const LEATHER := ["674a35", "4d3e32", "6e563d", "54413a"]
var _materials: Dictionary[String, StandardMaterial3D] = {}


func apply(model: Node3D, character_id: int) -> void:
	var index := posmod(character_id, SKIN.size())
	for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		var pigment: String
		match String(part.name):
			"Fixed": pigment = SKIN[index]
			"Features": pigment = "805a4e"
			"Hair": pigment = HAIR[index]
			"Vest", "Hem", "Cape", "Wrap": pigment = CLOTH[index]
			"Leather", "Cord": pigment = LEATHER[index]
			_: continue
		if not _materials.has(pigment):
			var material := StandardMaterial3D.new()
			material.albedo_color = Color.html(pigment)
			material.roughness = 0.88
			material.cull_mode = BaseMaterial3D.CULL_DISABLED
			_materials[pigment] = material
		part.material_override = _materials[pigment]
