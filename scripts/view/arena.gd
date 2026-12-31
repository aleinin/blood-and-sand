class_name Arena
extends Node3D
## Procedural sand arena with a reactive crowd.

const R := CombatSim.ARENA_RADIUS

var _crowd_mat := ShaderMaterial.new()
var _excite := 0.15
var _stains: Array[MeshInstance3D] = []


func _ready() -> void:
	_lighting()
	_sand()
	_walls()
	_crowd()
	_dust()


func excite(amount: float) -> void:
	_excite = minf(1.0, _excite + amount)


func _process(delta: float) -> void:
	_excite = move_toward(_excite, 0.15, delta * 0.22)
	_crowd_mat.set_shader_parameter("excite", _excite)


func _lighting() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-46, -38, 0)
	sun.light_color = Color("ffdfae")
	sun.light_energy = 1.05
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 45.0
	add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("c9a878")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("a99a94")
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	env.fog_enabled = true
	env.fog_light_color = Color("d9b988")
	env.fog_density = 0.003
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.08
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)


func _sand() -> void:
	var shader := Shader.new()
	shader.code = """shader_type spatial;
varying vec3 w;
float h(vec2 p){ vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
float n(vec2 p){ vec2 i = floor(p), f = fract(p); f = f*f*(3.0-2.0*f);
	return mix(mix(h(i), h(i+vec2(1,0)), f.x), mix(h(i+vec2(0,1)), h(i+vec2(1,1)), f.x), f.y); }
void vertex(){ w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment(){
	float v = n(w.xz*0.5)*0.5 + n(w.xz*2.1)*0.3 + n(w.xz*11.0)*0.2;
	float rake = sin(length(w.xz)*9.0 + n(w.xz*0.8)*5.0)*0.025;
	ALBEDO = mix(vec3(0.20,0.125,0.065), vec3(0.46,0.32,0.185), v + rake);
	ROUGHNESS = 1.0;
}"""
	var m := ShaderMaterial.new()
	m.shader = shader
	var disc := CylinderMesh.new()
	disc.top_radius = R + 1.0
	disc.bottom_radius = R + 1.0
	disc.height = 0.2
	disc.radial_segments = 64
	_add(disc, Vector3(0, -0.1, 0), m)


func _add(mesh: Mesh, at: Vector3, m: Material, turn := 0.0) -> MeshInstance3D:
	var inst := MeshInstance3D.new()
	inst.mesh = mesh
	inst.material_override = m
	inst.position = at
	inst.rotation.y = turn
	add_child(inst)
	return inst


func _box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b


func _walls() -> void:
	var stone := [Rig.mat(Color("b08a5c"), 0.95), Rig.mat(Color("a47e52"), 0.95), Rig.mat(Color("ba9666"), 0.95)]
	var trim := Rig.mat(Color("7c5c3a"), 0.9)
	var crimson := Rig.mat(Color("7d1717"), 0.95)
	var bronze := Rig.mat(Color("a8763a"), 0.4, 0.8)
	var wood := Rig.mat(Color("3d2717"), 0.9)
	var count := 40
	for i in count:
		var a := TAU * i / count
		var out := Vector3(sin(a), 0, cos(a))
		var width := TAU * (R + 0.6) / count
		var gate := i in [10, 30]
		_add(_box(Vector3(width * 1.04, 1.9, 0.6)), out * (R + 0.6) + Vector3.UP * 0.95, wood if gate else stone[i % 3], a)
		_add(_box(Vector3(width * 1.08, 0.16, 0.8)), out * (R + 0.6) + Vector3.UP * 1.95, trim, a)
		if i % 5 == 2:
			_add(_box(Vector3(0.95, 1.35, 0.06)), out * (R + 0.26) + Vector3.UP * 1.15, crimson, a)
			_add(_box(Vector3(1.1, 0.07, 0.1)), out * (R + 0.25) + Vector3.UP * 1.84, bronze, a)
			_add(_box(Vector3(0.95, 0.09, 0.07)), out * (R + 0.25) + Vector3.UP * 0.6, bronze, a)
		for tier in 7:
			var r := R + 1.6 + tier * 1.15
			_add(_box(Vector3(TAU * r / count * 1.06, 0.6, 1.2)), out * r + Vector3.UP * (1.9 + tier * 0.55), stone[(i + tier) % 3], a)


func _crowd() -> void:
	var shader := Shader.new()
	shader.code = """shader_type spatial;
uniform float excite = 0.15;
void vertex(){
	float id = float(INSTANCE_ID);
	float phase = fract(sin(id * 12.9898) * 43758.5) * 6.283;
	float keen = fract(sin(id * 78.233) * 12543.1);
	VERTEX.y += abs(sin(TIME * (4.0 + keen * 4.0) + phase)) * excite * (0.15 + 0.35 * keen);
	VERTEX.x += sin(TIME * 1.3 + phase) * 0.04;
}
void fragment(){ ALBEDO = COLOR.rgb; ROUGHNESS = 1.0; }"""
	_crowd_mat.shader = shader
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := CylinderMesh.new()
	body.top_radius = 0.17
	body.bottom_radius = 0.24
	body.height = 0.75
	body.radial_segments = 6
	body.rings = 1
	st.append_from(body, 0, Transform3D(Basis(), Vector3(0, 0.37, 0)))
	var head := SphereMesh.new()
	head.radius = 0.13
	head.height = 0.27
	head.radial_segments = 6
	head.rings = 4
	st.append_from(head, 0, Transform3D(Basis(), Vector3(0, 0.88, 0)))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var spots: Array[Vector3] = []
	for tier in 7:
		var r := R + 1.6 + tier * 1.15
		var seats := int(TAU * r / 0.62)
		for s in seats:
			if rng.randf() < 0.14: continue
			var a := TAU * s / seats + rng.randf_range(-0.012, 0.012)
			spots.append(Vector3(sin(a) * r, 2.2 + tier * 0.55, cos(a) * r))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = st.commit()
	mm.instance_count = spots.size()
	var tunics := [Color("8c7350"), Color("6e5a44"), Color("9b8a6c"), Color("7a3b2e"), Color("565b4a"), Color("a58f5d"), Color("5b4636")]
	for i in spots.size():
		mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * rng.randf_range(0.85, 1.1)), spots[i]))
		mm.set_instance_color(i, tunics[rng.randi() % tunics.size()].darkened(rng.randf() * 0.3))
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.material_override = _crowd_mat
	add_child(inst)


func _dust() -> void:
	var p := CPUParticles3D.new()
	p.amount = 70
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(R, 1.5, R)
	p.position.y = 1.8
	p.gravity = Vector3.ZERO
	p.direction = Vector3(1, 0.1, 0.3)
	p.initial_velocity_min = 0.1
	p.initial_velocity_max = 0.5
	p.mesh = Fx.speck(0.018, Color(1.0, 0.88, 0.65, 0.5))
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)


func stain(at: Vector2, size: float) -> void:
	var c := CylinderMesh.new()
	c.top_radius = size
	c.bottom_radius = size
	c.height = 0.004
	c.radial_segments = 9
	var m := Rig.mat(Color(0.30, 0.02, 0.015, 0.85), 0.7)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var inst := _add(c, Vector3(at.x, 0.008 + _stains.size() * 0.0001, at.y), m, randf() * TAU)
	inst.scale.x = randf_range(0.6, 1.5)
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_stains.append(inst)
	if _stains.size() > 90: _stains.pop_front().queue_free()


func clear_stains() -> void:
	for s in _stains: s.queue_free()
	_stains.clear()
