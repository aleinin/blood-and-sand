class_name FighterView
extends Node3D
## Draws one Fighter. Reads simulation state and never changes it.

const INTENT := {"white": Color("f2ead8"), "yellow": Color("ffc233"), "red": Color("ff3b2a"), "blue": Color("4aa8ff"), "purple": Color("b05cff")}

var fighter: Fighter
var rig: Rig
var hold := 0.0        ## local hit-stop, never touches the simulation
var victorious := false
var _tilt: Node3D
var _push := Vector3.ZERO
var _pushed_at := -9.0
var _lean := Vector2.ZERO
var _flip := 1.0          ## progress of the current acrobatic dodge
var _flip_kind := ""
var _flip_side := 1.0
var _was_dodging := false
var _yaw := 0.0
var _stride := 0.0
var _shake := 0.0
var _trail := MeshInstance3D.new()
var _trail_mesh := ImmediateMesh.new()
var _points: Array = []
var _ground := MeshInstance3D.new()
var _ground_mat := StandardMaterial3D.new()
var _ground_serial := -1


func setup(f: Fighter) -> void:
	fighter = f
	_yaw = f.yaw
	_tilt = Node3D.new()
	add_child(_tilt)
	rig = Rig.new()
	_tilt.add_child(rig)
	rig.build(f.def.look)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_trail.mesh = _trail_mesh
	_trail.material_override = m
	_trail.top_level = true
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_trail)
	_ground_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ground_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ground_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ground.material_override = _ground_mat
	_ground.position.y = 0.03
	_ground.visible = false
	_ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ground)


func hit_stop(time: float, shake := 0.0) -> void:
	hold = maxf(hold, time)
	_shake = maxf(_shake, shake)


## A blow landed. dir is the world direction it travels in.
func punch(dir: Vector2, power: float) -> void:
	_pushed_at = Time.get_ticks_msec() / 1000.0
	_push = Vector3(dir.x, 0.16 + power * 0.07, dir.y) * (2.6 + power * 2.0)
	rig.jolt(Vector3(dir.x, 0, dir.y).rotated(Vector3.UP, -_yaw), power * 2.2)


func _process(delta: float) -> void:
	if fighter == null: return
	_update_ground()
	if hold > 0.0:
		hold -= delta / maxf(Engine.time_scale, 0.01)
		rig.position.x = randf_range(-1, 1) * _shake
		return
	rig.position.x = 0.0
	_shake = 0.0
	var at := fighter.prev_pos.lerp(fighter.pos, Engine.get_physics_interpolation_fraction())
	var goal := Vector3(at.x, 0, at.y)
	position = position.lerp(goal, 1.0 - exp(-40.0 * delta)) if position.distance_to(goal) < 2.0 else goal
	_yaw = lerp_angle(_yaw, fighter.yaw, 1.0 - exp(-28.0 * delta))
	rotation.y = _yaw
	_animate(delta)
	_update_trail()


func _animate(delta: float) -> void:
	var f := fighter
	if f.state == Fighter.State.DEAD or (f.state == Fighter.State.DOWN and f.state_time < f.stun - 0.32):
		if rig.ragdoll == null:
			_flip = 1.0
			_tilt.transform = Transform3D.IDENTITY
			if Time.get_ticks_msec() / 1000.0 - _pushed_at > 0.25: _push = Vector3(f.vel.x, 1.8, f.vel.y)   # online, the fall can arrive before the hit
			rig.fall(_push)
		rig.step_ragdoll(delta, f.pos, 0.0 if f.state == Fighter.State.DEAD else 2.5)
		return
	if rig.ragdoll: rig.rise()
	var target: Dictionary = Poses.GUARD
	var damping := 0.62
	var now := f.state_time + Engine.get_physics_interpolation_fraction() * Engine.time_scale / Engine.physics_ticks_per_second
	var snap := false
	var rate := 14.0
	var spin := 0.0
	var walk := true
	match f.state:
		Fighter.State.BLOCK:
			target = Poses.BLOCK
			rate = 26.0
		Fighter.State.CHARGE:
			target = Poses.attack("overhead", 0)
			rate = 16.0
		Fighter.State.DODGE:
			if not _was_dodging: _begin_flip()
			target = {"roll": Poses.TUCK, "back": Poses.ARCH if _flip < 0.3 else Poses.TUCK, "side": Poses.WHIRL}[_flip_kind]
			if _flip > 0.68: target = Poses.GUARD   # unfold for the landing
			rate = 22.0
			damping = 0.8
			walk = false
		Fighter.State.STAGGER:
			target = Poses.STAGGER
			rate = 13.0
			damping = 0.32
			walk = false
		Fighter.State.BROKEN:
			target = Poses.BROKEN
			rate = 11.0
			damping = 0.4
			walk = false
		Fighter.State.ATTACK:
			walk = f.attack.anim != "kick"
			var a := f.attack
			var up := Poses.attack(a.anim, 0)
			var end := Poses.attack(a.anim, 1)
			match f.attack_phase():
				0:
					target = up
					rate = maxf(16.0, 4.6 / f.windup())
					damping = 0.8
				1:
					var p: float = clampf((now - f.windup()) / a.active, 0.0, 1.0)
					target = Poses.mix(up, end, 1.0 - pow(1.0 - p, 2.0))
					snap = true
					walk = end.has("run")
					if a.anim == "spin": spin = p * 360.0
				2:
					var r: float = (f.state_time - f.windup() - a.active) / a.recovery
					target = Poses.mix(end, Poses.GUARD, smoothstep(0.15, 0.9, r))
					rate = 15.0
		_:
			if victorious: target = Poses.VICTORY
	target = target.duplicate()
	if walk: _add_stride(target, delta)
	var breath := sin(Time.get_ticks_msec() * (0.006 if f.exhausted else 0.0025) + f.id)
	target["spine"] = target.get("spine", Vector3.ZERO) + Vector3(breath * (6.0 if f.exhausted else 1.6) + (12.0 if f.exhausted else 0.0), 0, 0)
	# Lean into movement so starts, stops and turns carry weight.
	_lean = _lean.lerp(f.vel.rotated(_yaw), 1.0 - exp(-9.0 * delta))
	target["spine"] += Vector3(_lean.y * 2.1, 0, _lean.x * -1.8)
	rig.set_pose(target, rate, damping, snap, delta)
	rig.rotation_degrees.y = spin
	_was_dodging = f.state == Fighter.State.DODGE
	_apply_flip(delta)


func _begin_flip() -> void:
	var local := fighter.dodge_dir.rotated(_yaw)   # -y is forward
	_flip = 0.0
	_flip_side = 1.0 if local.x < 0.0 else -1.0
	_flip_kind = "roll" if local.y < -0.7 else ("back" if local.y > 0.7 else "side")


## Whole-body rotation about the hips. It finishes quickly if the dodge flows into an attack.
func _apply_flip(delta: float) -> void:
	if _flip >= 1.0:
		_tilt.transform = Transform3D.IDENTITY
		return
	_flip = minf(1.0, _flip + delta / (Fighter.DODGE_TIME * 0.92 if _was_dodging else 0.12))
	var p := smoothstep(0.0, 1.0, _flip)
	var arc := sin(p * PI)
	var hips := Vector3(0, 0.85, 0)
	var turn := Basis.IDENTITY
	var lift := 0.0
	match _flip_kind:
		"roll":
			turn = Basis(Vector3.RIGHT, -TAU * p)
			lift = -0.34 * arc
		"back":
			turn = Basis(Vector3.RIGHT, TAU * p)
			lift = 0.62 * arc
		"side":
			turn = Basis(Vector3.BACK, _flip_side * 0.75 * arc) * Basis(Vector3.UP, _flip_side * TAU * p)
			lift = -0.08 * arc
	_tilt.transform = Transform3D(turn, hips - turn * hips + Vector3(0, lift, 0))


func _add_stride(target: Dictionary, delta: float) -> void:
	var speed := fighter.vel.length()
	if speed < 0.15: return
	_stride += delta * speed * 2.7
	var amount := clampf(speed / 6.0, 0.2, 1.0)
	var local := fighter.vel.normalized().rotated(_yaw)   # -y is forward
	for leg: Array in [["l", 0.0], ["r", PI]]:
		var s := sin(_stride + leg[1])
		var lift := maxf(0.0, cos(_stride + leg[1]))
		target["th_" + leg[0]] = Vector3(-local.y * s * 46.0 * amount + lift * 22.0 * amount + 6.0, 0, local.x * s * 30.0 * amount)
		target["kn_" + leg[0]] = Vector3(-14.0 - lift * 62.0 * amount, 0, 0)
	target["drop"] = float(target.get("drop", 0.0)) + absf(sin(_stride)) * 0.045 * amount
	target["pelvis"] = Vector3(-local.y * 8.0 * amount * -1.0, sin(_stride) * 7.0 * amount, 0)


func _update_trail() -> void:
	var swinging: bool = fighter.attack_phase() == 1 and not fighter.attack.anim in ["bash", "kick", "charge"]
	if swinging: _points.append([rig.blade_base.global_position, rig.blade_tip.global_position, 1.0])
	for p: Array in _points: p[2] -= get_process_delta_time() * 6.0
	_points = _points.filter(func(p: Array) -> bool: return p[2] > 0.0)
	_trail_mesh.clear_surfaces()
	if _points.size() < 2: return
	var color: Color = INTENT.white if fighter.attack.intent == "white" else INTENT[fighter.attack.intent]
	_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for p: Array in _points:
		_trail_mesh.surface_set_color(Color(color, 0.0))
		_trail_mesh.surface_add_vertex(p[0])
		_trail_mesh.surface_set_color(Color(color, p[2] * 0.6))
		_trail_mesh.surface_add_vertex(p[1])
	_trail_mesh.surface_end()


## Danger zone under heavy enemy attacks. It is built from the same numbers as the hit test.
func _update_ground() -> void:
	var show_it: bool = fighter.attack_phase() in [0, 1] and fighter.attack.intent != "white"
	_ground.visible = show_it
	if not show_it: return
	if _ground_serial != fighter.attack_serial:
		_ground_serial = fighter.attack_serial
		_ground.mesh = _sector(fighter.attack)
	var p := clampf(fighter.state_time / fighter.windup(), 0.0, 1.0)
	_ground_mat.albedo_color = Color(INTENT[fighter.attack.intent], 0.08 + 0.34 * p * p)


func _sector(a: Dictionary) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var travel: float = a.lunge * a.active
	if travel > 2.5:   # charges: a lane
		var w: float = a.reach * 0.8
		var l: float = travel + a.reach
		for v: Vector3 in [Vector3(-w, 0, 0), Vector3(w, 0, 0), Vector3(w, 0, -l), Vector3(-w, 0, 0), Vector3(w, 0, -l), Vector3(-w, 0, -l)]:
			st.add_vertex(v)
		return st.commit()
	var lo := deg_to_rad(minf(a.from, a.to) - a.width)
	var hi := deg_to_rad(maxf(a.from, a.to) + a.width)
	var r: float = a.reach + travel
	for i in 32:
		var a0 := lerpf(lo, hi, i / 32.0)
		var a1 := lerpf(lo, hi, (i + 1) / 32.0)
		st.add_vertex(Vector3.ZERO)
		st.add_vertex(Vector3(-sin(a0), 0, -cos(a0)) * r)
		st.add_vertex(Vector3(-sin(a1), 0, -cos(a1)) * r)
	return st.commit()
