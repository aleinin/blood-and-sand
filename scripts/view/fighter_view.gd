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
var everyone: Dictionary = {}   ## fighter id -> view, to find who is holding me
var guide := false        ## show my reach on the sand
var _trail := MeshInstance3D.new()
var _strips: Array = []   ## {color, points: [base, tip, life]}
var _trail_serial := -1
var _trail_at := 0.0
var _mark: Zone           ## what my next attack, or this enemy's current one, will cover
var _mark_from := Vector3.ZERO
var _mark_serial := -1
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
	_trail.mesh = ImmediateMesh.new()
	_trail.material_override = m
	_trail.top_level = true
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_trail)
	_mark = Zone.new()
	add_child(_mark)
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
	rig.glow(INTENT.blue, 0.08 + 0.05 * sin(Time.get_ticks_msec() * 0.02) if fighter.steady() and fighter.alive() else 0.0)
	_update_mark(delta)
	_tangle.visible = fighter.state == Fighter.State.SNARED and fighter.held_by == 0
	if hold > 0.0:
		hold -= delta / maxf(Engine.time_scale, 0.01)
		rig.position.x = randf_range(-1, 1) * _shake
		return
	rig.position.x = 0.0
	var at := fighter.prev_pos.lerp(fighter.pos, Engine.get_physics_interpolation_fraction())
	var goal := Vector3(at.x, 0, at.y)
	if fighter.attack_phase() == 0 and fighter.attack.leap:
		goal.y = sin(PI * clampf((fighter.state_time / fighter.windup() - 0.15) / 0.85, 0.0, 1.0)) * 1.7
	if fighter.held_by and everyone.has(fighter.held_by):   # stuck on the spear, wherever it goes
		var tip: Vector3 = everyone[fighter.held_by].rig.blades.r[1].global_position
		goal = Vector3(tip.x, maxf(0.0, tip.y - 1.05 * float(fighter.def.look.height)), tip.z)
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
			target = Poses.over(target, Poses.IMPALED if f.held_by else Poses.SNARED)
			grounded = f.held_by == 0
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
			walking = (a.dash or a.drift > 0.0) and f.attack_phase() == 1
			grounded = not (a.leap and f.attack_phase() == 0)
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


## Trails follow the hit test's own path in small steps, so what you see is exactly what can hit.
func _update_trails(delta: float) -> void:
	var a := fighter.attack
	var phase := fighter.attack_phase()
	if phase >= 1 and a.limb != "body" and a.projectile <= 0.0:
		var hero: bool = fighter.def.has("trail")
		if _trail_serial != fighter.attack_serial:
			_trail_serial = fighter.attack_serial
			_trail_at = 0.0
			var anim := fighter.anim()
			var color: Color = Color("ffa030") if a.ult or fighter.frenzy >= Fighter.FRENZY_MAX or fighter.moves_to("riposte", fighter.attack_id) else (Color(fighter.def.trail) if hero else INTENT[a.intent])
			for n in (2 if a.limb == "both" else 1): _strips.append({"color": color, "hero": hero, "line": not (anim in Poses.SPINS or anim.begins_with("slash") or anim.begins_with("cross")), "points": []})
		var now := fighter.state_time + Engine.get_physics_interpolation_fraction() * Engine.time_scale / Engine.physics_ticks_per_second
		var goal := 1.0 if phase == 2 else clampf((now - fighter.windup()) / a.active, 0.0, 1.0)
		var steps := ceili((goal - _trail_at) * 40.0)
		var place := Transform3D(Basis(Vector3.UP, _yaw) * Basis.from_scale(Vector3.ONE * float(fighter.def.look.height)), position)
		var count := 2 if a.limb == "both" else 1
		for k in steps:
			var p := lerpf(_trail_at, goal, float(k + 1) / steps)
			var lines := Blade.lines(fighter.def.look, a.limb, fighter.anim(), p)
			for n in count:
				_strips[_strips.size() - count + n].points.append([place * (lines[n][0] as Vector3).lerp(lines[n][1], 0.3), place * (lines[n][1] as Vector3), 1.0])
		_trail_at = maxf(_trail_at, goal)
	var mesh: ImmediateMesh = _trail.mesh
	mesh.clear_surfaces()
	for s: Dictionary in _strips:
		for p: Array in s.points: p[2] -= delta * 3.4
		s.points = s.points.filter(func(p: Array) -> bool: return p[2] > 0.0)
	_strips = _strips.filter(func(s: Dictionary) -> bool: return not s.points.is_empty() or s == _strips[-1])
	if not _strips.any(func(s: Dictionary) -> bool: return s.points.size() > 1): return
	mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for s: Dictionary in _strips:
		var c: Color = s.color
		for i in s.points.size() - 1:
			var p: Array = s.points[i]
			var q: Array = s.points[i + 1]
			_band(mesh, p, q, 0.0, 0.84, Color(c, 0.0), Color(c, 0.42), 0.0)
			_band(mesh, p, q, 0.84, 1.0, Color(c.lightened(0.55), 0.95), Color(c.lightened(0.75), 0.95), 0.0)
			if s.line: _streak(mesh, p, q, c, 0.055, 0.8, 0.0)
			if s.hero and s.line: _streak(mesh, p, q, c, 0.13, 0.5, 0.05)
			if s.hero: _band(mesh, p, q, 0.2, 1.0, Color(c, 0.05), Color(c, 0.38), 0.045)   # the same sweep on the sand
	mesh.surface_end()


## One slice of a trail between two moments, from fraction u to v along the weapon. ground > 0 flattens it to that height.
func _band(mesh: ImmediateMesh, p: Array, q: Array, u: float, v: float, cu: Color, cv: Color, ground: float) -> void:
	for corner: Array in [[p, u, cu], [p, v, cv], [q, v, cv], [p, u, cu], [q, v, cv], [q, u, cu]]:
		var c: Color = corner[2]
		var at: Vector3 = (corner[0][0] as Vector3).lerp(corner[0][1], corner[1])
		if ground > 0.0: at.y = ground
		mesh.surface_set_color(Color(c, c.a * float(corner[0][2])))
		mesh.surface_add_vertex(at)


## A ribbon along the path of the tip, so thrusts show as clearly as swings.
func _streak(mesh: ImmediateMesh, p: Array, q: Array, c: Color, wide: float, alpha: float, ground: float) -> void:
	var a: Vector3 = p[1]
	var b: Vector3 = q[1]
	if ground > 0.0:
		a.y = ground
		b.y = ground
	var along := Vector3(b.x - a.x, 0, b.z - a.z)
	if along.length() < 0.002: return
	var side := along.normalized().cross(Vector3.UP) * wide
	var light := c.lightened(0.5)
	for v: Array in [[a - side, p[2]], [a + side, p[2]], [b + side, q[2]], [a - side, p[2]], [b + side, q[2]], [b - side, q[2]]]:
		mesh.surface_set_color(Color(light, alpha * float(v[1])))
		mesh.surface_add_vertex(v[0])


## The sand shows exactly what the hit test will cover: my next attack, or an enemy's attack on its way.
func _update_mark(delta: float) -> void:
	var f := fighter
	var phase := f.attack_phase()
	var foe := f.def.has("ai") and phase in [0, 1]
	var helpless := f.state in [Fighter.State.DOWN, Fighter.State.BROKEN, Fighter.State.SNARED, Fighter.State.DEAD]
	_mark.visible = foe or (guide and not helpless)
	if not _mark.visible: return
	var swinging := phase in [0, 1]
	var move := f.attack_id if foe else f.next_move()
	var serial := f.attack_serial if swinging else f.attack_serial + 1
	if swinging and _mark_serial != serial: _mark_from = Vector3(f.pos.x, 0, f.pos.y) - _travelled()
	_mark_serial = serial if swinging else -1
	_mark.show_move(f, move, f.anim_of(move, serial), 0.25)
	var drift := f.vel * f.vel.length() / 100.0   # a walk takes a moment to stop when a swing starts
	var at := _mark_from if swinging and f.attack.drift <= 0.0 else position * Vector3(1, 0, 1) + (Vector3.ZERO if swinging else Vector3(drift.x, 0, drift.y))
	_mark.global_transform = Transform3D(Basis(Vector3.UP, _yaw if not swinging else f.yaw), at + Vector3(0, 0.03, 0))
	if foe:
		var p := clampf(f.state_time / f.windup(), 0.0, 1.0)
		var strong: float = 0.45 if f.attack.intent == "white" else 1.0
		_mark.paint(INTENT[f.attack.intent], (0.05 + 0.3 * p * p) * strong, (0.35 + 0.6 * p) * strong)
		return
	var caught := false
	for v: FighterView in everyone.values():
		if v.fighter.team != f.team and v.fighter.alive() and _mark.covers(v.fighter.pos): caught = true
	var color := Color("ffc930") if caught else Color(1, 1, 1)
	if move == f.def.moves.get("riposte", ""): color = Color("ff9a2e")
	_mark.paint(color, 0.13 if caught else 0.07, 0.95 if caught else 0.45)


## Distance this swing has already covered, when it is first seen partway through.
func _travelled() -> Vector3:
	var d := Blade.advance(fighter.attack, fighter.windup(), fighter.state_time)
	return Vector3(fighter.forward().x, 0, fighter.forward().y) * d
