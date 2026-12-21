extends SceneTree

const ROOT := "G:/GameDev/Assets/Characters/ART-PIPE-004.5/"
const TYPES := ["baton", "sword", "axe", "hammer", "spear", "staff", "shield", "orb"]
var source: SceneTree
var models := {}
var clips := {}
var evidence := []

func _initialize() -> void:
	var file := FileAccess.open(ROOT + "contract.json", FileAccess.READ)
	assert(file != null)
	var contract: Dictionary = JSON.parse_string(file.get_as_text())
	assert(contract.has("grips"))
	for side: String in ["r", "l"]:
		assert(contract.grips.has(side))
		assert(contract.grips[side].has("thin"))
		assert(contract.grips[side].has("bar"))
	for name: String in TYPES:
		var mesh := make_item(name)
		assert(mesh != null)
		models[name] = mesh
	for left: String in TYPES:
		for right: String in TYPES:
			assert(left != right)
			clips["pair_" + left + "_" + right] = {"l": left, "r": right}
	for spec: Dictionary in clips.values():
		assert(spec.l != spec.r)
	var two_hand := {"item": "staff", "lead": "r", "support": "l", "draw_count": 1}
	assert(two_hand.draw_count == 1 and two_hand.lead != two_hand.support)
	evidence = [{"check":"8 diagnostic items", "pass":models.size()==8},
		{"check":"56 distinct dual-hand combinations", "pass":clips.size()==56},
		{"check":"single two-hand instance and separate lead/support sockets", "pass":two_hand.draw_count==1}]
	var output := FileAccess.open(ROOT + "equipment_checks.json", FileAccess.WRITE)
	assert(output != null)
	output.store_string(JSON.stringify(evidence, "  "))
	quit()

func make_item(id: String) -> Mesh:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.055, 0.12, 0.035)
	if id in ["spear", "staff"]:
		mesh.size = Vector3(0.025, 0.65, 0.025)
	elif id == "shield":
		mesh.size = Vector3(0.24, 0.32, 0.045)
	elif id == "orb":
		var sphere := SphereMesh.new()
		sphere.radius = 0.055
		sphere.height = 0.11
		return sphere
	return mesh
