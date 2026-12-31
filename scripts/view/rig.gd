class_name Rig
extends Node3D
## Procedural gladiator body. To use real models later, make another node with the same
## surface: build(look), set_pose, plant, unwind, jolt, fall, rise, step_ragdoll, flash, glow, blades, net_bundle.

const JOINTS := ["pelvis", "spine", "neck", "sh_r", "el_r", "wr_r", "sh_l", "el_l", "wr_l", "th_l", "kn_l", "th_r", "kn_r"]

var joints: Dictionary = {}
var shield: Node3D
var blades: Dictionary = {}   ## hand -> [base node, tip node]
var net_bundle: Node3D
var _glow := Color(0, 0, 0, 0)
var pose: Dictionary = {}
var _hip_height := 0.95
var _flash_material := StandardMaterial3D.new()
var _meshes: Array[MeshInstance3D] = []
var _flash := 0.0
var ragdoll: Ragdoll
var _speed: Dictionary = {}
var _rise := 0.0
var _fallen: Dictionary = {}
var _fallen_at := Vector3.ZERO


func build(look: Dictionary) -> void:
	var bulk: float = look.bulk
	scale = Vector3.ONE * float(look.height)
	var skin := mat(Color(look.skin), 0.75)
	var cloth := mat(Color(look.cloth), 0.95)
	var metal := mat(Color(look.metal), 0.38, 0.85)
	var iron := mat(Color("b9bcc0"), 0.28, 0.9)
	var leather := mat(Color("4a2e1c"), 0.85)
	_flash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flash_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_flash_material.albedo_color = Color(1, 1, 1, 0)

	var pelvis := joint("pelvis", self, Vector3(0, _hip_height, 0))
	limb(pelvis, 0.17 * bulk, 0.19 * bulk, 0.2, Vector3(0, 0.02, 0), cloth, 0.78)
	limb(pelvis, 0.18 * bulk, 0.27 * bulk, 0.34, Vector3(0, -0.17, 0), cloth, 0.8)
	limb(pelvis, 0.195 * bulk, 0.195 * bulk, 0.1, Vector3(0, 0.1, 0), metal, 0.8)
	for i in 5:
		box(pelvis, Vector3(0.05, 0.26, 0.015), Vector3((i - 2) * 0.065 * bulk, -0.1, -0.2 * bulk), leather)

	var spine := joint("spine", pelvis, Vector3(0, 0.12, 0))
	limb(spine, 0.2 * bulk, 0.165 * bulk, 0.24, Vector3(0, 0.12, 0), skin, 0.72)
	limb(spine, 0.215 * bulk, 0.215 * bulk, 0.24, Vector3(0, 0.34, 0), skin, 0.68)
	for side: float in [-1.0, 1.0]:
		ball(spine, Vector3(0.115, 0.085, 0.06) * bulk, Vector3(side * 0.095 * bulk, 0.37, -0.12 * bulk), skin)
		limb(spine, 0.05, 0.1, 0.1, Vector3(side * 0.1 * bulk, 0.48, 0), skin, 0.9)
	var strap := box(spine, Vector3(0.055, 0.62, 0.02), Vector3(0, 0.28, -0.162 * bulk), leather)
	strap.rotation_degrees.z = 38

	var neck := joint("neck", spine, Vector3(0, 0.48, 0))
	limb(neck, 0.065, 0.08, 0.12, Vector3(0, 0.05, 0), skin)
	ball(neck, Vector3(0.105, 0.135, 0.12), Vector3(0, 0.2, -0.01), skin)
	_helmet(neck, look.helmet, metal, cloth)

	for side: String in ["r", "l"]:
		var s := 1.0 if side == "r" else -1.0
		var sh := joint("sh_" + side, spine, Vector3(s * 0.255 * bulk, 0.41, 0))
		ball(sh, Vector3.ONE * 0.095 * bulk, Vector3.ZERO, metal if side == "r" else skin)
		limb(sh, 0.075 * bulk, 0.058 * bulk, 0.29, Vector3(0, -0.15, 0), cloth if side == "r" else skin)
		var el := joint("el_" + side, sh, Vector3(0, -0.3, 0))
		ball(el, Vector3.ONE * 0.06 * bulk, Vector3.ZERO, skin)
		limb(el, 0.06 * bulk, 0.043, 0.26, Vector3(0, -0.13, 0), metal if side == "r" else leather)
		var th := joint("th_" + side, pelvis, Vector3(s * 0.105 * bulk, -0.06, 0))
		limb(th, 0.1 * bulk, 0.072 * bulk, 0.42, Vector3(0, -0.21, 0), skin)
		var kn := joint("kn_" + side, th, Vector3(0, -0.43, 0))
		ball(kn, Vector3.ONE * 0.073 * bulk, Vector3.ZERO, metal if side == "l" else skin)
		limb(kn, 0.075 * bulk, 0.045, 0.4, Vector3(0, -0.2, 0), metal if side == "l" else leather)
		var ft := joint("ft_" + side, kn, Vector3(0, -0.4, 0))
		box(ft, Vector3(0.1, 0.07, 0.25), Vector3(0, -0.015, -0.055), leather)

	var wrist := joint("wr_r", joints.el_r, Vector3(0, -0.29, 0))
	ball(wrist, Vector3.ONE * 0.052, Vector3.ZERO, skin)
	var off_hand := joint("wr_l", joints.el_l, Vector3(0, -0.29, 0))
	ball(off_hand, Vector3.ONE * 0.052, Vector3.ZERO, skin)
	if look.weapon == "trident": _trident(wrist, iron, leather)
	else: _sword("r", wrist, iron, metal, leather, Blade.TIP[look.weapon])
	if look.weapon == "dual": _sword("l", off_hand, iron, metal, leather, Blade.TIP.dual)
	shield = Node3D.new()
	add_child(shield)
	if look.shield == "scutum": _scutum(cloth, metal)
	elif look.shield == "round": _round_shield(cloth, metal)
	elif look.shield == "net":
		net_bundle = Node3D.new()
		off_hand.add_child(net_bundle)
		for k in 5:
			var rope := ball(net_bundle, Vector3(0.05, 0.16, 0.05), Vector3((k - 2) * 0.03, -0.12, 0.02 * (k % 2)), mat(Color("a08a5c"), 1.0))
			rope.rotation_degrees = Vector3(k * 17, 0, (k - 2) * 16)
	pose = {}


func joint(id: String, parent: Node3D, at: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = id
	n.position = at
	parent.add_child(n)
	joints[id] = n
	return n


static func mat(color: Color, roughness := 0.8, metallic := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = roughness
	m.metallic = metallic
	return m


func _mesh(parent: Node3D, mesh: Mesh, at: Vector3, m: Material) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = m
	inst.material_overlay = _flash_material
	inst.position = at
	parent.add_child(inst)
	_meshes.append(inst)
	return inst


func limb(parent: Node3D, top: float, bottom: float, length: float, at: Vector3, m: Material, flatten := 1.0) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = length
	c.radial_segments = 10
	c.rings = 1
	var inst := _mesh(parent, c, at, m)
	inst.scale.z = flatten
	return inst


func ball(parent: Node3D, radii: Vector3, at: Vector3, m: Material) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = 1.0
	s.height = 2.0
	s.radial_segments = 12
	s.rings = 7
	var inst := _mesh(parent, s, at, m)
	inst.scale = radii
	return inst


func box(parent: Node3D, size: Vector3, at: Vector3, m: Material) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _mesh(parent, b, at, m)


func _helmet(neck: Node3D, type: String, metal: Material, cloth: Material) -> void:
	if type == "none":   # hair and a headband
		ball(neck, Vector3(0.118, 0.12, 0.13), Vector3(0, 0.245, 0.012), mat(Color("2a1b12"), 0.95))
		limb(neck, 0.119, 0.121, 0.028, Vector3(0, 0.245, 0), cloth, 1.06)
		return
	ball(neck, Vector3(0.13, 0.13, 0.145), Vector3(0, 0.25, 0), metal)
	var dark := mat(Color("120d0a"), 1.0)
	if type == "cap":
		limb(neck, 0.135, 0.14, 0.035, Vector3(0, 0.225, 0), metal, 1.1)
		return
	limb(neck, 0.13, 0.215, 0.03, Vector3(0, 0.235, 0.01), metal, 1.1)      # brim
	limb(neck, 0.128, 0.115, 0.2, Vector3(0, 0.15, -0.012), metal, 1.08)    # face guard
	for side: float in [-1.0, 1.0]:
		box(neck, Vector3(0.06, 0.028, 0.02), Vector3(side * 0.048, 0.19, -0.142), dark)
	if type == "bull":
		for side: float in [-1.0, 1.0]:
			var horn := limb(neck, 0.004, 0.04, 0.26, Vector3(side * 0.2, 0.37, -0.03), mat(Color("d8cbb0"), 0.6))
			horn.rotation_degrees = Vector3(-14, 0, side * -38)
	else:
		box(neck, Vector3(0.022, 0.12, 0.27), Vector3(0, 0.4, 0.01), metal)
		box(neck, Vector3(0.05, 0.1, 0.34), Vector3(0, 0.49, 0.03), cloth)


## Blades run along -Z from the hand. Their length comes from Blade.TIP, which the hit test also uses.
func _sword(side: String, wrist: Node3D, iron: Material, metal: Material, leather: Material, tip_at: float) -> void:
	var grip := limb(wrist, 0.018, 0.018, 0.16, Vector3.ZERO, leather)
	grip.rotation_degrees.x = 90
	ball(wrist, Vector3.ONE * 0.032, Vector3(0, 0, 0.1), metal)
	box(wrist, Vector3(0.035, 0.13, 0.03), Vector3(0, 0, -0.085), metal)
	var length := tip_at - 0.22
	var wide := 0.05 + 0.02 * tip_at
	box(wrist, Vector3(0.014, wide, length), Vector3(0, 0, -0.1 - length * 0.5), iron)
	var point := limb(wrist, 0.0, wide * 0.5, 0.12, Vector3(0, 0, -0.1 - length - 0.06), iron)
	point.rotation_degrees.x = -90
	point.scale.x = 0.25
	_mark(side, wrist, 0.3, tip_at)


func _trident(wrist: Node3D, iron: Material, wood: Material) -> void:
	var shaft := limb(wrist, 0.019, 0.019, 1.62, Vector3(0, 0, -0.19), wood)
	shaft.rotation_degrees.x = 90
	box(wrist, Vector3(0.24, 0.03, 0.03), Vector3(0, 0, -1.0), iron)
	for x: float in [-0.105, 0.0, 0.105]:
		var long := 0.3 if x == 0.0 else 0.24
		var prong := limb(wrist, 0.002, 0.016, long, Vector3(x, 0, -1.0 - long * 0.5), iron)
		prong.rotation_degrees.x = -90
	_mark("r", wrist, 0.75, Blade.TIP.trident)


func _mark(side: String, wrist: Node3D, from: float, to: float) -> void:
	blades[side] = []
	for z: float in [from, to]:
		var n := Node3D.new()
		n.position.z = -z
		wrist.add_child(n)
		blades[side].append(n)


func _scutum(cloth: Material, metal: Material) -> void:
	for i in 7:
		var a := deg_to_rad((i - 3) * 13.0)
		var plank := box(shield, Vector3(0.105, 1.0, 0.03), Vector3(sin(a) * 0.45, 0, 0.45 - cos(a) * 0.45), cloth)
		plank.rotation.y = -a
		for y: float in [-0.5, 0.5]:
			var rim := box(shield, Vector3(0.11, 0.035, 0.045), Vector3(sin(a) * 0.45, y, 0.45 - cos(a) * 0.45), metal)
			rim.rotation.y = -a
	ball(shield, Vector3(0.1, 0.12, 0.08), Vector3(0, 0, -0.03), metal)
	box(shield, Vector3(0.03, 0.8, 0.02), Vector3(0, 0, -0.022), metal)


func _round_shield(cloth: Material, metal: Material) -> void:
	for part: Array in [[0.34, 0.03, 0.0, metal], [0.3, 0.035, -0.008, cloth]]:
		var disc := limb(shield, part[0], part[0], part[1], Vector3(0, 0, part[2]), part[3])
		(disc.mesh as CylinderMesh).radial_segments = 20
		disc.rotation_degrees.x = 90
	ball(shield, Vector3(0.09, 0.09, 0.07), Vector3(0, 0, -0.03), metal)


## Follow a pose. Angles are degrees. Low damping lets limbs overshoot and settle.
## snap = true tracks exactly, and the swing's momentum carries on into the next pose.
func set_pose(target: Dictionary, rate: float, damping: float, snap: bool, delta: float) -> void:
	delta = minf(delta, 0.05)
	var steps := maxi(1, ceili(rate * delta / 0.3))
	var dt := delta / steps
	for id: String in JOINTS:
		var a: Vector3 = pose.get(id, Vector3.ZERO)
		var v: Vector3 = _speed.get(id, Vector3.ZERO)
		var goal: Vector3 = target.get(id, Vector3.ZERO)
		if snap:
			v = ((goal - a) / maxf(delta, 0.001)).limit_length(1400.0) * 0.6
			a = goal
		else:
			for n in steps:
				v += ((goal - a) * rate * rate - v * 2.0 * damping * rate) * dt
				a += v * dt
		pose[id] = a
		_speed[id] = v
		joints[id].rotation_degrees = a
	var w := 1.0 if snap else 1.0 - exp(-rate * delta)
	pose["drop"] = lerpf(pose.get("drop", 0.0), target.get("drop", 0.0), w)
	pose["shield"] = (pose.get("shield", Vector3.ZERO) as Vector3).lerp(target.get("shield", Vector3.ZERO), w)
	joints.pelvis.position = Vector3(0, _hip_height - float(pose.drop), 0)
	if _rise > 0.0:   # climb out of the ragdoll into the animation
		_rise = maxf(0.0, _rise - delta / 0.32)
		var t := 1.0 - _rise * _rise * (3.0 - 2.0 * _rise)
		for id: String in JOINTS:
			joints[id].quaternion = (_fallen[id] as Quaternion).slerp(joints[id].quaternion, t)
		joints.pelvis.position = _fallen_at.lerp(joints.pelvis.position, t)
	for side: String in ["l", "r"]: joints["ft_" + side].rotation = Vector3.ZERO
	# Shield rides on the left hand but keeps a body-space facing.
	shield.basis = Basis.from_euler((pose.shield as Vector3) * PI / 180.0)
	shield.position = to_local(joints.el_l.to_global(Vector3(0, -0.2, 0))) + shield.basis * Vector3(0, 0, -0.09)


## After an idle that spins a blade right round, drop the extra turns so it does not unwind.
func unwind() -> void:
	for id: String in ["wr_r", "wr_l"]:
		var a: Vector3 = pose.get(id, Vector3.ZERO)
		pose[id] = Vector3(wrapf(a.x, -180.0, 180.0), a.y, a.z)


## Bend the legs so the feet rest on these ground points, lowering the hips if they must stretch.
func plant(left: Vector3, right: Vector3, weight_l: float, weight_r: float, yaw: float) -> void:
	var size := scale.x
	var feet := {"l": left + Vector3(0, 0.05 * size, 0), "r": right + Vector3(0, 0.05 * size, 0)}
	var weight := {"l": weight_l, "r": weight_r}
	var longest := 0.82 * size
	var lower := 0.0
	for side: String in feet:
		if weight[side] <= 0.0: continue
		var hip: Vector3 = joints["th_" + side].global_position
		var flat := Vector2(hip.x - feet[side].x, hip.z - feet[side].z).length()
		var height := sqrt(maxf(longest * longest - flat * flat, 0.09 * size * size))
		lower = maxf(lower, (hip.y - feet[side].y - height) * weight[side])
	lower = minf(lower, 0.13 * size)   # beyond this the trailing foot drags instead
	joints.pelvis.global_position.y -= lower
	var forward := Vector3(-sin(yaw), 0, -cos(yaw))
	var side_axis := Vector3(cos(yaw), 0, -sin(yaw))
	for side: String in feet:
		if weight[side] <= 0.0: continue
		var th: Node3D = joints["th_" + side]
		var kn: Node3D = joints["kn_" + side]
		var ft: Node3D = joints["ft_" + side]
		var hip := th.global_position
		var to: Vector3 = feet[side] - hip
		var d := clampf(to.length(), 0.12, 0.829 * size)
		var dir := to.normalized()
		var l1 := 0.43 * size
		var l2 := 0.40 * size
		var along := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
		var bend := sqrt(maxf(0.0, l1 * l1 - along * along))
		var out := (forward + side_axis * (0.25 if side == "r" else -0.25)).normalized()
		var pole := (out - dir * out.dot(dir)).normalized()
		var knee := hip + dir * along + pole * bend
		var was := [th.quaternion.normalized(), kn.quaternion.normalized()]
		_aim("th_" + side, hip - knee, side_axis)
		th.scale = Vector3.ONE
		th.quaternion = (was[0] as Quaternion).slerp(th.quaternion.normalized(), weight[side])
		_aim("kn_" + side, knee - (hip + dir * d), side_axis)
		kn.scale = Vector3.ONE
		kn.quaternion = (was[1] as Quaternion).slerp(kn.quaternion.normalized(), weight[side])
		if weight[side] > 0.5:
			var raised := clampf((feet[side].y - 0.05 * size) * 3.5, 0.0, 0.8)
			ft.global_basis = Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, -raised) * Basis.from_scale(Vector3.ONE * size)
	shield.position.y -= lower / size


func glow(color: Color, alpha: float) -> void:
	_glow = Color(color, alpha)


## Knock the body about without leaving the animation. dir is in body space, -z forward.
func jolt(dir: Vector3, power: float) -> void:
	var kicks := {
		"spine": Vector3(dir.z * -150.0, randf_range(-90, 90) + dir.x * 70.0, dir.x * -130.0),
		"neck": Vector3(dir.z * 190.0, randf_range(-90, 90), dir.x * 150.0),
		"pelvis": Vector3(dir.z * -50.0, 0, dir.x * -50.0),
		"sh_l": Vector3(randf_range(20, 130), 0, randf_range(-150, -30)), "el_l": Vector3(randf_range(-120, 60), 0, 0),
		"sh_r": Vector3(randf_range(20, 130), 0, randf_range(30, 150)), "el_r": Vector3(randf_range(-120, 60), 0, 0),
		"kn_l": Vector3(-90, 0, 0), "kn_r": Vector3(-90, 0, 0),
	}
	for id: String in kicks: _speed[id] = (_speed.get(id, Vector3.ZERO) as Vector3) + kicks[id] * power


func fall(push: Vector3) -> void:
	var j := func(id: String, at: Vector3) -> Vector3: return joints[id].to_global(at)
	var points: Array[Vector3] = [
		j.call("pelvis", Vector3.ZERO), j.call("spine", Vector3(0, 0.41, 0)), j.call("neck", Vector3(0, 0.2, 0)),
		j.call("el_r", Vector3.ZERO), j.call("wr_r", Vector3.ZERO), j.call("el_l", Vector3.ZERO), j.call("el_l", Vector3(0, -0.29, 0)),
		j.call("kn_r", Vector3.ZERO), j.call("kn_r", Vector3(0, -0.4, 0)), j.call("kn_l", Vector3.ZERO), j.call("kn_l", Vector3(0, -0.4, 0)),
		j.call("sh_r", Vector3.ZERO), j.call("sh_l", Vector3.ZERO), j.call("th_r", Vector3.ZERO), j.call("th_l", Vector3.ZERO)]
	_rise = 0.0
	ragdoll = Ragdoll.new(points, push)


func rise() -> void:
	for id: String in JOINTS:
		_fallen[id] = joints[id].quaternion.normalized()
		joints[id].scale = Vector3.ONE
	_fallen_at = joints.pelvis.position
	_speed.clear()
	_rise = 1.0
	ragdoll = null


func step_ragdoll(delta: float, tether: Vector2, pull: float) -> void:
	ragdoll.step(delta, tether, pull)
	var p := ragdoll.at
	var hips := p[Ragdoll.HIP_R] - p[Ragdoll.HIP_L]
	var chest := p[Ragdoll.SH_R] - p[Ragdoll.SH_L]
	joints.pelvis.global_transform = Transform3D(_frame(p[Ragdoll.CHEST] - p[Ragdoll.PELVIS], hips), p[Ragdoll.PELVIS])
	_aim("spine", p[Ragdoll.CHEST] - p[Ragdoll.PELVIS], chest)
	_aim("neck", p[Ragdoll.HEAD] - p[Ragdoll.CHEST], chest)
	for row: Array in [["sh_r", Ragdoll.SH_R, Ragdoll.EL_R], ["el_r", Ragdoll.EL_R, Ragdoll.HAND_R], ["sh_l", Ragdoll.SH_L, Ragdoll.EL_L], ["el_l", Ragdoll.EL_L, Ragdoll.HAND_L]]:
		_aim(row[0], p[row[1]] - p[row[2]], chest)
	for row: Array in [["th_r", Ragdoll.HIP_R, Ragdoll.KN_R], ["kn_r", Ragdoll.KN_R, Ragdoll.FT_R], ["th_l", Ragdoll.HIP_L, Ragdoll.KN_L], ["kn_l", Ragdoll.KN_L, Ragdoll.FT_L]]:
		_aim(row[0], p[row[1]] - p[row[2]], hips)
	joints.wr_r.rotation_degrees = (joints.wr_r.rotation_degrees as Vector3).lerp(Vector3(-80, 0, 0), 1.0 - exp(-6.0 * delta))
	var strap: Transform3D = joints.el_l.global_transform
	shield.global_transform = Transform3D(strap.basis * Basis(Vector3.RIGHT, deg_to_rad(-90)), strap * Vector3(0, -0.2, 0))
	shield.position += shield.basis * Vector3(0, 0, -0.09)
	if shield.global_position.y < 0.12: shield.global_position.y = 0.12


func _frame(up: Vector3, right: Vector3) -> Basis:
	var y := up.normalized()
	var x := right - y * right.dot(y)
	if x.length() < 0.01: x = y.cross(Vector3.FORWARD) if absf(y.z) < 0.9 else y.cross(Vector3.RIGHT)
	x = x.normalized()
	return Basis(x, y, x.cross(y)) * Basis.from_scale(Vector3.ONE * scale.x)


func _aim(id: String, up: Vector3, right: Vector3) -> void:
	joints[id].global_basis = _frame(up, right)


func flash(color: Color, strength := 0.5) -> void:
	_flash_material.albedo_color = color
	_flash = strength


func _process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta / maxf(Engine.time_scale, 0.01) * 7.0)
	if _flash <= 0.0 and _glow.a > 0.0: _flash_material.albedo_color = _glow
	else: _flash_material.albedo_color.a = _flash
