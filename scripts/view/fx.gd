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
