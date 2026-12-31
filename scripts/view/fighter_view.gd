class_name FighterView
extends Node3D
## Draws one Fighter. Reads simulation state and never changes it.

const INTENT := {"white": Color("f2ead8"), "yellow": Color("ffc233"), "red": Color("ff3b2a"), "blue": Color("4aa8ff"), "purple": Color("b05cff")}

var fighter: Fighter
var rig: Rig
var hold := 0.0        ## local hit-stop, never touches the simulation
var victorious := false
var _style := ""
var _push := Vector3.ZERO
var _pushed_at := -9.0
var _lean := Vector2.ZERO
var _flip := 1.0          ## progress of the current acrobatic dodge
var _flip_kind := ""
var _flip_side := 1.0
var _was_dodging := false
var _tilt := Node3D.new()
var _yaw := 0.0
var _shake := 0.0
var _feet := Feet.new()
var _legs := 0.0          ## 1 = feet follow the ground, 0 = legs follow the pose
var _idle: Array = []
var _idle_step := 0
var _idle_time := 0.0
var _idle_wait := 2.0
var _reaction := 0
var _trails: Array = []
var _ground := MeshInstance3D.new()
var _ground_mat := StandardMaterial3D.new()
var _ground_serial := -1
var _tangle: MeshInstance3D


func setup(f: Fighter) -> void:
	fighter = f
	_yaw = f.yaw
	_style = f.def.look.stance
	position = Vector3(f.pos.x, 0, f.pos.y)
	rotation.y = _yaw
	_idle_wait = randf_range(0.8, 3.0)
	add_child(_tilt)
	rig = Rig.new()
	_tilt.add_child(rig)
	rig.build(f.def.look)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	for side: String in rig.blades:
		var trail := MeshInstance3D.new()
		trail.mesh = ImmediateMesh.new()
		trail.material_override = m
		trail.top_level = true
		trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(trail)
		_trails.append({"side": side, "mesh": trail.mesh, "points": []})
	_ground_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_ground_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ground_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_ground.material_override = _ground_mat
	_ground.position.y = 0.03
	_ground.visible = false
	_ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_ground)
	_tangle = Fx.net_mesh(0.62 * float(f.def.look.bulk), 1.9 * float(f.def.look.height))
	_tangle.position.y = 0.85 * float(f.def.look.height)
	_tangle.visible = false
	add_child(_tangle)


func hit_stop(time: float, shake := 0.0) -> void:
	hold = maxf(hold, time)
	_shake = maxf(_shake, shake)


## A blow landed. dir is the world direction it travels in.
func punch(dir: Vector2, power: float) -> void:
	_pushed_at = Time.get_ticks_msec() / 1000.0
	_push = Vector3(dir.x, 0.16 + power * 0.07, dir.y) * (2.6 + power * 2.0)
	_reaction = randi() % Poses.STAGGERS.size()
	rig.jolt(Vector3(dir.x, 0, dir.y).rotated(Vector3.UP, -_yaw), power * 2.2)


func _process(delta: float) -> void:
	if fighter == null: return
	_update_ground()
	rig.glow(INTENT.blue, 0.08 + 0.05 * sin(Time.get_ticks_msec() * 0.02) if fighter.steady() and fighter.alive() else 0.0)
	_tangle.visible = fighter.state == Fighter.State.SNARED
	if hold > 0.0:
		hold -= delta / maxf(Engine.time_scale, 0.01)
		rig.position.x = randf_range(-1, 1) * _shake
		return
	rig.position.x = 0.0
	var at := fighter.prev_pos.lerp(fighter.pos, Engine.get_physics_interpolation_fraction())
	var goal := Vector3(at.x, 0, at.y)
	position = position.lerp(goal, 1.0 - exp(-40.0 * delta)) if position.distance_to(goal) < 2.0 else goal
	_yaw = lerp_angle(_yaw, fighter.yaw, 1.0 - exp(-28.0 * delta))
	rotation.y = _yaw
	_animate(delta)
	_update_trails(delta)


func _animate(delta: float) -> void:
	var f := fighter
	if f.state == Fighter.State.DEAD or (f.state == Fighter.State.DOWN and f.state_time < f.stun - 0.32):
		if rig.ragdoll == null:
			_flip = 1.0
			_tilt.transform = Transform3D.IDENTITY
			if Time.get_ticks_msec() / 1000.0 - _pushed_at > 0.25: _push = Vector3(f.vel.x, 1.8, f.vel.y)   # online, the fall can arrive before the hit
			rig.fall(_push)
		rig.step_ragdoll(delta, f.pos, 0.0 if f.state == Fighter.State.DEAD else 2.5)
		_feet.reset()
		_legs = 0.0
		return
	if rig.ragdoll: rig.rise()
	var target: Dictionary = Poses.stance(_style)
	var damping := 0.62
	var snap := false
	var rate := 13.0
	var spin := 0.0
	var wide := 0.0
	var walking := true
	var grounded := true
	var now := f.state_time + Engine.get_physics_interpolation_fraction() * Engine.time_scale / Engine.physics_ticks_per_second
	match f.state:
		Fighter.State.MOVE:
			if victorious: target = Poses.over(target, Poses.VICTORY)
			else: target = _idle_pose(target, delta)
		Fighter.State.BLOCK:
			target = Poses.block(_style)
			rate = 26.0
			wide = 0.5
		Fighter.State.CHARGE:
			target = Poses.attack(DB.attack(f.def.moves.charged).anims[0], 0, _style)
			rate = 16.0
			wide = 0.7
		Fighter.State.DODGE:
			if not _was_dodging: _begin_flip()
			target = {"roll": Poses.TUCK, "back": Poses.ARCH if _flip < 0.3 else Poses.TUCK, "side": Poses.WHIRL}[_flip_kind]
			if _flip > 0.68: target = Poses.stance(_style)   # unfold for the landing
			rate = 22.0
			damping = 0.8
			grounded = false
		Fighter.State.STAGGER:
			target = Poses.over(target, Poses.STAGGERS[_reaction])
			rate = 14.0
			damping = 0.32
			walking = false
		Fighter.State.SNARED:
			target = Poses.over(target, Poses.SNARED)
			target["spine"] += Vector3(sin(now * 17.0) * 7.0, sin(now * 13.0) * 14.0, 0)
			walking = false
		Fighter.State.BROKEN:
			target = Poses.BROKEN
			rate = 11.0
			damping = 0.4
			grounded = false
		Fighter.State.ATTACK:
			var a := f.attack
			var anim := f.anim()
			walking = a.dash and f.attack_phase() == 1
			wide = 1.0
			match f.attack_phase():
				0:
					target = Poses.attack(anim, 0, _style)
					rate = maxf(16.0, 4.6 / maxf(f.windup(), 0.01))
					damping = 0.8
				1:
					var p: float = clampf((now - f.windup()) / a.active, 0.0, 1.0)
					target = Poses.swing(anim, p, _style)   # exactly what the hit test uses
					snap = true
					if anim in Poses.SPINS: spin = p * 360.0
				2:
					var r: float = (f.state_time - f.windup() - a.active) / maxf(a.recovery, 0.01)
					target = Poses.mix(Poses.attack(anim, 1, _style), Poses.stance(_style), smoothstep(0.3, 1.0, r))
					rate = 14.0
	if f.state != Fighter.State.MOVE: _stop_idle()
	target = target.duplicate()
	_lean = _lean.lerp(f.vel.rotated(_yaw), 1.0 - exp(-8.0 * delta))
	if not snap:
		var tick := Time.get_ticks_msec() * 0.001
		var breath := sin(tick * (6.0 if f.exhausted else 2.4) + f.id)
		target["spine"] += Vector3(breath * (6.0 if f.exhausted else 1.8) + (12.0 if f.exhausted else 0.0) + _lean.y * 2.1,
			sin(tick * 0.7 + f.id * 2.0) * 3.0, _lean.x * -1.8 + sin(tick * 0.9 + f.id) * 1.6)
		target["pelvis"] = Vector3(0, 0, sin(tick * 0.9 + f.id) * 2.0)
	if walking and f.vel.length() > 1.0: target["drop"] = float(target.get("drop", 0.0)) + 0.03
	rig.set_pose(target, rate, damping, snap, delta)
	rig.rotation_degrees.y = spin
	_was_dodging = f.state == Fighter.State.DODGE
	_apply_flip(delta)
	if grounded and _flip >= 1.0:
		_legs = minf(1.0, _legs + delta * 9.0)
		_feet.update(delta, position, _yaw + deg_to_rad(spin), f.vel, f.def.look.height, wide, walking)
		rig.plant(_feet.at.l, _feet.at.r, _legs, 0.0 if f.state == Fighter.State.ATTACK and f.attack.limb == "foot" else _legs, _yaw + deg_to_rad(spin))
	else:
		_legs = 0.0
		_feet.reset()


## Now and then, do something human while waiting.
func _idle_pose(target: Dictionary, delta: float) -> Dictionary:
	var calm := fighter.vel.length() < (2.6 if fighter.def.has("ai") else 0.4)
	if not calm:
		_stop_idle()
		return target
	if _idle.is_empty():
		_idle_wait -= delta
		if _idle_wait > 0.0: return target
		_idle = Poses.IDLES[Poses.IDLES_FOR[_style].pick_random()]
		_idle_step = 0
		_idle_time = 0.0
	_idle_time += delta
	if _idle_time > _idle[_idle_step][0]:
		_idle_time = 0.0
		_idle_step += 1
		if _idle_step >= _idle.size():
			_stop_idle()
			rig.unwind()
			return target
	return Poses.over(target, _idle[_idle_step][1])


func _stop_idle() -> void:
	if _idle.is_empty(): return
	_idle = []
	_idle_wait = randf_range(1.2, 4.0)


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


func _update_trails(delta: float) -> void:
	var a := fighter.attack
	for t: Dictionary in _trails:
		if fighter.attack_phase() == 1 and a.limb in [t.side, "both"]:
			var b: Array = rig.blades[t.side]
			t.points.append([b[0].global_position, b[1].global_position, 1.0])
		for p: Array in t.points: p[2] -= delta * 6.0
		t.points = t.points.filter(func(p: Array) -> bool: return p[2] > 0.0)
		var mesh: ImmediateMesh = t.mesh
		mesh.clear_surfaces()
		if t.points.size() < 2: continue
		var color: Color = Color("ffb24a") if a.ult else INTENT[a.intent]
		mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		for p: Array in t.points:
			mesh.surface_set_color(Color(color, 0.0))
			mesh.surface_add_vertex(p[0])
			mesh.surface_set_color(Color(color, p[2] * (0.85 if a.ult else 0.55)))
			mesh.surface_add_vertex(p[1])
		mesh.surface_end()


## Danger zone under heavy enemy attacks, drawn from the same weapon path as the hit test.
func _update_ground() -> void:
	var show_it: bool = fighter.attack_phase() in [0, 1] and fighter.attack.intent in ["yellow", "red"]
	_ground.visible = show_it
	if not show_it: return
	if _ground_serial != fighter.attack_serial:
		_ground_serial = fighter.attack_serial
		_ground.mesh = _danger(fighter.attack)
	var p := clampf(fighter.state_time / fighter.windup(), 0.0, 1.0)
	_ground_mat.albedo_color = Color(INTENT[fighter.attack.intent], 0.08 + 0.34 * p * p)


func _danger(a: Dictionary) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var reach := Blade.reach(fighter.def.look, a) + 0.2
	if fighter.anim() in Poses.SPINS:
		var r := reach + float(a.step)
		for i in 40:
			st.add_vertex(Vector3.ZERO)
			for n: int in [i, i + 1]: st.add_vertex(Vector3(sin(n * TAU / 40.0), 0, cos(n * TAU / 40.0)) * r)
		return st.commit()
	var w := 0.6 if a.dash else 0.5
	var l: float = reach + a.step
	for v: Vector3 in [Vector3(-w, 0, 0), Vector3(w, 0, 0), Vector3(w, 0, -l), Vector3(-w, 0, 0), Vector3(w, 0, -l), Vector3(-w, 0, -l)]:
		st.add_vertex(v)
	return st.commit()
