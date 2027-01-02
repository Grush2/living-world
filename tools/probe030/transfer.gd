extends RefCounted

const Preview := preload("res://presentation/characters/early_character_preview.gd")
const BASE := "G:/GameDev/Assets/Characters/ART-PIPE-004.5/godot/"
const SOURCE := "res://art_sources/probe030/UAL1_Standard.glb"
var actors: Array[Node3D] = []
var rigs: Array[Skeleton3D] = []
var players: Array[AnimationPlayer] = []
var indexes: Array[int] = []
var offsets: Array[Basis] = []
var lengths: Array[float] = []
var donor: Skeleton3D
var ratio := 1.0

static func model(path: String) -> Node3D:
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	if doc.append_from_file(path,state) != OK:
		return null
	return doc.generate_scene(state) as Node3D


func setup(stage: Node3D) -> bool:
	var original := model(SOURCE)
	if original == null:
		return false
	stage.add_child(original)
	original.hide()
	donor = original.find_children("*","Skeleton3D",true,false)[0]
	var src: AnimationPlayer = original.find_children("*","AnimationPlayer",true,false)[0]
	var colors := preload("res://presentation/characters/early_character_colors.gd").new()
	for i in 2:
		var actor := model(BASE + "Bfitted.glb")
		if actor == null:
			return false
		stage.add_child(actor)
		colors.apply(actor, 3)
		actors.append(actor)
		var rig: Skeleton3D = actor.find_children("*","Skeleton3D",true,false)[0]
		rigs.append(rig)
		var grip := preload("res://presentation/characters/flint_grip.gd").new()
		grip.prepare(rig)
		rig.add_child(grip)
		var mount := BoneAttachment3D.new()
		rig.add_child(mount)
		mount.bone_name = "hand_r"
		mount.add_child(grip.stone())
	var ref := model(BASE + "Library.glb")
	if ref == null:
		return false
	var old: AnimationPlayer = ref.find_children("*","AnimationPlayer",true,false)[0]
	var anim := old.get_animation("walk")
	var lib := AnimationLibrary.new()
	lib.add_animation("walk",anim)
	var base := AnimationPlayer.new()
	actors[0].add_child(base)
	base.add_animation_library("",lib)
	ref.free()
	players.assign([base,src])
	for i in 2:
		var player := players[i]
		player.speed_scale = 0
		player.play("walk" if i == 0 else "Walk_Loop",0.0)
		player.seek(0,true)
		lengths.append(player.current_animation_length)
	var target := rigs[1]
	for i in target.get_bone_count():
		var n := target.get_bone_name(i)
		var j := donor.find_bone("Head" if n == "head" else ("root" if n == "Root" else n))
		if j < 0: print("Unmapped ",n)
		indexes.append(j)
		var correction := Basis.IDENTITY
		if j >= 0:
			var a := donor.get_bone_global_rest(j)
			var b := target.get_bone_global_rest(i)
			correction = a.basis.inverse() * b.basis
			if n == "pelvis":
				ratio = b.origin.y / a.origin.y
			# Match limb directions while retaining MPFB's bone roll.
			if n.get_slice("_",0) in ["upperarm","lowerarm","calf","thigh"]:
				correction = a.basis.inverse() * Basis(Quaternion(b.basis.y.normalized(),a.basis.y.normalized())) * b.basis
		offsets.append(correction.orthonormalized())
	print("MAPPING ",indexes.size()-indexes.count(-1),"/",indexes.size()," durations ",lengths)
	return indexes.count(-1)==0


func pose(k: int,phase: float) -> void:
	players[k].seek(lengths[k]*phase,true)
	if k == 0:
		return
	var target := rigs[1]
	for i in indexes.size():
		var n := target.get_bone_name(i)
		var stem := n.get_slice("_",0)
		if stem in ["thumb","index","pinky","ring","middle","hand"]:
			continue
		var j := indexes[i]
		var parent := target.get_bone_parent(i)
		var b := donor.get_bone_global_pose(j).basis * offsets[i]
		if parent >= 0:
			b = target.get_bone_global_pose(parent).basis.inverse() * b
		target.set_bone_pose_rotation(i,b.orthonormalized().get_rotation_quaternion())
		if n == "pelvis":
			var shift := donor.get_bone_pose_position(j) - donor.get_bone_rest(j).origin
			target.set_bone_pose_position(i,target.get_bone_rest(i).origin + ratio*shift)


func joint(k: int,n: String) -> Vector3:
	return rigs[k].get_bone_global_pose(rigs[k].find_bone(n)).origin


func measure(k: int) -> Dictionary:
	var stride := 0.0
	var floor_y := INF
	var times := [PackedVector3Array(),PackedVector3Array()]
	var max_gap := 0.0
	for i in 65:
		pose(k,i/64.0)
		var a := joint(k,"ball_l")
		var b := joint(k,"ball_r")
		times[0].append(a)
		times[1].append(b)
		stride = maxf(stride,absf(a.z-b.z)*2)
		floor_y = minf(floor_y,minf(a.y,b.y))
		max_gap = maxf(max_gap,minf(a.y,b.y))
	var stats := {"cycle_m":stride,"floor_y":floor_y,"vertical_range_mm":(max_gap-floor_y)*1000}
	for side in 2:
		var pts: PackedVector3Array = times[side]
		var slip := 0.0
		var hits := 0
		for i in 64:
			if maxf(pts[i].y,pts[i+1].y) <= floor_y+.024:
				slip += absf(pts[i+1].z-pts[i].z+stride/64.0)
				hits += 1
		stats["left" if side==0 else "right"] = {"samples":hits,"slip_mm":slip*1000,"mean_mm":slip*1000/maxi(1,hits),"slip_cm_s":slip*100*64*.833333/(maxi(1,hits)*stride),"seam_mm":pts[0].distance_to(pts[64])*1000}
	return stats
