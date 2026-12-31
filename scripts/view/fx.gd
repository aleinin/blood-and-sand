class_name Fx
extends RefCounted
## One-shot particle bursts.


static func speck(size: float, color: Color) -> Mesh:
	var b := BoxMesh.new()
	b.size = Vector3.ONE * size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	if color.a < 1.0: m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	b.material = m
	return b


static func burst(parent: Node3D, at: Vector3, dir: Vector3, count: int, size: float, color: Color, speed: float, life := 0.5, gravity := -9.0) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = count
	p.lifetime = life
	p.direction = dir if dir.length() > 0.01 else Vector3.UP
	p.spread = 38.0
	p.initial_velocity_min = speed * 0.35
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, gravity, 0)
	p.scale_amount_min = 0.4
	p.scale_amount_max = 1.3
	p.mesh = speck(size, color)
	p.position = at
	parent.add_child(p)
	p.emitting = true
	p.finished.connect(p.queue_free)


## A net drawn as a grid of ropes on a stretched ball.
static func net_mesh(radius: float, height: float) -> MeshInstance3D:
	var ball := SphereMesh.new()
	ball.radius = radius
	ball.height = height
	var shader := Shader.new()
	shader.code = """shader_type spatial;
render_mode cull_disabled;
void fragment(){
	vec2 g = fract(vec2(UV.x * 18.0 + UV.y * 7.0, UV.y * 11.0 - UV.x * 4.0));
	if (g.x > 0.14 && g.y > 0.14) discard;
	ALBEDO = vec3(0.55, 0.45, 0.27);
	ROUGHNESS = 1.0;
}"""
	var m := ShaderMaterial.new()
	m.shader = shader
	var inst := MeshInstance3D.new()
	inst.mesh = ball
	inst.material_override = m
	return inst


## An expanding ring of dust for ground slams.
static func ring(parent: Node3D, at: Vector2, size: float, color: Color) -> void:
	for i in 26:
		var a := TAU * i / 26.0
		var d := Vector3(sin(a), 0.12, cos(a))
		burst(parent, Vector3(at.x, 0.1, at.y) + d * size * 0.25, d, 3, 0.09, color, size * 2.6, 0.5, -3.0)


## A shield spinning flat through the air.
static func shield_disc(color: Color) -> Node3D:
	var out := Node3D.new()
	for part: Array in [[Vector3(0.62, 0.05, 0.9), color, 0.0], [Vector3(0.68, 0.035, 0.08), Color("d9a441"), 0.44], [Vector3(0.68, 0.035, 0.08), Color("d9a441"), -0.44], [Vector3(0.2, 0.1, 0.2), Color("d9a441"), 0.0]]:
		var m := MeshInstance3D.new()
		m.mesh = speck(1.0, part[1])
		m.scale = part[0]
		m.position.z = part[2]
		out.add_child(m)
	return out
