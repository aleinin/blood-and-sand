class_name Rig
extends Node3D
## Procedural gladiator body. To use real models later, make another node with the same
## surface: build(look), set_pose(pose, weight), flash(color), blade_tip, blade_base.

const JOINTS := ["pelvis", "spine", "neck", "sh_r", "el_r", "wr_r", "sh_l", "el_l", "th_l", "kn_l", "th_r", "kn_r"]

var joints: Dictionary = {}
var shield: Node3D
var blade_tip: Node3D
var blade_base: Node3D
var pose: Dictionary = {}
var _hip_height := 0.95
var _flash_material := StandardMaterial3D.new()
var _meshes: Array[MeshInstance3D] = []
var _flash := 0.0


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
		box(kn, Vector3(0.1, 0.07, 0.25), Vector3(0, -0.415, -0.055), leather)

	var wrist := joint("wr_r", joints.el_r, Vector3(0, -0.29, 0))
	ball(wrist, Vector3.ONE * 0.052, Vector3.ZERO, skin)
	_gladius(wrist, iron, metal, leather, 1.25 if look.helmet == "bull" else 1.0)
	shield = Node3D.new()
	add_child(shield)
	if look.shield == "scutum": _scutum(cloth, metal)
	else: _round_shield(cloth, metal)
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


func _gladius(wrist: Node3D, iron: Material, metal: Material, leather: Material, size: float) -> void:
	# Blade runs along -Z from the hand.
	var grip := limb(wrist, 0.018, 0.018, 0.16, Vector3(0, 0, 0), leather)
	grip.rotation_degrees.x = 90
	ball(wrist, Vector3.ONE * 0.032, Vector3(0, 0, 0.1), metal)
	box(wrist, Vector3(0.035, 0.13, 0.03), Vector3(0, 0, -0.085), metal)
	var length := 0.62 * size
	box(wrist, Vector3(0.014, 0.062 * size, length), Vector3(0, 0, -0.1 - length * 0.5), iron)
	var tip := limb(wrist, 0.0, 0.031 * size, 0.12, Vector3(0, 0, -0.1 - length - 0.06), iron)
	tip.rotation_degrees.x = -90
	tip.scale.x = 0.25
	blade_base = Node3D.new()
	blade_base.position.z = -0.25
	wrist.add_child(blade_base)
	blade_tip = Node3D.new()
	blade_tip.position.z = -0.2 - length
	wrist.add_child(blade_tip)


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


## Blend toward a pose. Angles are degrees; missing joints relax to zero.
func set_pose(target: Dictionary, weight: float) -> void:
	for id: String in JOINTS:
		pose[id] = (pose.get(id, Vector3.ZERO) as Vector3).lerp(target.get(id, Vector3.ZERO), weight)
		joints[id].rotation_degrees = pose[id]
	pose["drop"] = lerpf(pose.get("drop", 0.0), target.get("drop", 0.0), weight)
	pose["shield"] = (pose.get("shield", Vector3.ZERO) as Vector3).lerp(target.get("shield", Vector3.ZERO), weight)
	joints.pelvis.position.y = _hip_height - float(pose.drop)
	# Shield rides on the left hand but keeps a body-space facing.
	var hand: Vector3 = global_transform.affine_inverse() * (joints.el_l.global_transform * Vector3(0, -0.2, 0))
	shield.basis = Basis.from_euler((pose.shield as Vector3) * PI / 180.0)
	shield.position = hand + shield.basis * Vector3(0, 0, -0.09)


func flash(color: Color, strength := 0.75) -> void:
	_flash_material.albedo_color = color
	_flash = strength


func _process(delta: float) -> void:
	_flash = maxf(0.0, _flash - delta * 5.0)
	_flash_material.albedo_color.a = _flash
