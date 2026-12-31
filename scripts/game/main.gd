extends Node3D
## Runs a local fight: gathers inputs, steps the simulation, shows events.
## Automated run: godot --path . -- --demo=<fight index> --shots=<folder>

var sim: CombatSim
var me: Fighter
var brains: Dictionary = {}
var views: Dictionary = {}
var fight_index := 0
var running := false
var ending := -1.0
var stats := {}
var arena := Arena.new()
var camera := Camera3D.new()
var hud := Hud.new()
var menu := Menu.new()
var local := LocalInput.new()
var bot: PlayerBot
var slowmo := SlowMo.new()
var _spotlight: Fighter
var _shake := 0.0
var _focus := Vector3.ZERO
var _demo := -1
var _shots := ""
var _shot_at := 1.0
var _fall_at := 0.0
var _slow_at := 0


func _ready() -> void:
	add_child(arena)
	camera.fov = 42.0
	add_child(camera)
	var layer := CanvasLayer.new()
	add_child(layer)
	hud.camera = camera
	layer.add_child(hud)
	layer.add_child(menu)
	menu.fight_chosen.connect(start)
	menu.resumed.connect(_resume)
	menu.setting_changed.connect(func(id: String, on: bool) -> void:
		if id == "intent": hud.show_intent = on
		if id == "slowmo": slowmo.enabled = on)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--demo="): _demo = int(arg.get_slice("=", 1))
		if arg.begins_with("--shots="): _shots = arg.get_slice("=", 1)
	_load_fight(0)
	menu.title()
	if _demo >= 0:
		if _shots != "":
			await get_tree().create_timer(0.6).timeout
			await _capture("menu")
		start(_demo)
		bot = PlayerBot.new(me, 0.8, 4)


func _load_fight(index: int) -> void:
	for v: Node in views.values(): v.queue_free()
	views.clear()
	brains.clear()
	arena.clear_stains()
	fight_index = index
	sim = CombatSim.new()
	me = sim.add("player", 1, Vector2(0, 5))
	var foes: Array = DB.fights()[index].enemies
	for i in foes.size():
		var e := sim.add(foes[i], 2, Vector2(i * 3.0 - (foes.size() - 1) * 1.5, -4), PI)
		brains[e.id] = Brain.new(e, randi())
	for f in sim.fighters:
		var v := FighterView.new()
		add_child(v)
		v.setup(f)
		views[f.id] = v
	hud.sim = sim
	hud.me = me
	local.locked = null
	ending = -1.0
	_spotlight = null
	slowmo.reset()
	stats = {"parries": 0, "dodges": 0, "taken": 0.0, "dealt": 0.0}


func start(index: int) -> void:
	_load_fight(index)
	running = true
	menu.hide()


func _resume() -> void:
	running = true
	menu.hide()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and ending < 0.0:
		if running:
			running = false
			slowmo.reset()
			menu.pause()
		elif menu.paused: _resume()
	elif running: local.handle(event, me, sim)


func _physics_process(delta: float) -> void:
	if not running: return
	var inputs := {}
	for id: int in brains: inputs[id] = brains[id].think(delta, sim)
	if ending < 0.0 and me.alive():
		inputs[me.id] = bot.think(delta, sim) if bot else local.read(me, sim, camera)
	sim.step(delta, inputs)
	for e in sim.take_events(): _show(e)
	if ending < 0.0 and sim.winner() != 0:
		ending = 0.0
		arena.excite(1.0)
		if sim.winner() == me.team: views[me.id].victorious = true
	if ending >= 0.0:
		ending += delta
		if ending > 2.4:
			running = false
			menu.result(me.alive(), fight_index, "Time %d s     Damage dealt %d     Damage taken %d     Perfect parries %d     Perfect dodges %d" % [
				sim.time - 2.4, stats.dealt, stats.taken, stats.parries, stats.dodges])


func _show(e: Dictionary) -> void:
	var who := sim.by_id(e.who)
	var from := sim.by_id(e.from)
	var view: FighterView = views[e.who]
	var mine := who == me
	var out := Vector3.UP
	var contact := Vector3(who.pos.x, 1.2, who.pos.y)
	if from:
		var d := (who.pos - from.pos).normalized()
		out = Vector3(d.x, 0.5, d.y)
		contact -= Vector3(d.x, 0, d.y) * 0.4
	match e.type:
		"hit":
			var big: bool = e.heavy
			stats["taken" if mine else "dealt"] += e.amount
			view.rig.flash(Color(1, 0.9, 0.8) if not mine else Color(1, 0.2, 0.1))
			view.punch(Vector2(out.x, out.z), 2.0 if big else 1.0)
			_stop(e, 0.09 if big else 0.04)
			_shake = maxf(_shake, 0.22 if big else (0.16 if mine else 0.09))
			if menu.settings.blood:
				Fx.burst(self, contact, out, 26 if big else 14, 0.05, Color("7a0f0a"), 5.5 if big else 3.8, 0.6)
				arena.stain(who.pos + Vector2(out.x, out.z) * randf_range(0.2, 1.0), randf_range(0.1, 0.32 if big else 0.2))
			Fx.burst(self, Vector3(who.pos.x, 0.1, who.pos.y), out, 8, 0.05, Color("c9a26b"), 2.2, 0.5)
			hud.say(("CRITICAL %d" if e.crit else "%d") % e.amount, who.pos, Hud.GOLD if e.crit else (Color("ff6a55") if mine else Hud.PARCHMENT), 34 if e.crit else 24)
			if e.crit and not mine: _cinematic(who, 0.2, 0.22, 0.25)
			if mine: hud.hurt()
			arena.excite(0.25 if big else 0.08)
		"block":
			view.punch(Vector2(out.x, out.z), 0.45)
			_stop(e, 0.03)
			_shake = maxf(_shake, 0.07)
			Fx.burst(self, contact, -out, 9, 0.03, Color("ffcf7a"), 4.0, 0.3)
		"parry", "perfect_parry":
			var perfect: bool = e.type == "perfect_parry"
			if perfect and mine:
				stats.parries += 1
				_cinematic(from, 0.22, 0.24, 0.25)
			_stop(e, 0.13 if perfect else 0.06)
			_shake = maxf(_shake, 0.15 if perfect else 0.06)
			Fx.burst(self, contact, -out, 34 if perfect else 12, 0.035, Color("fff0c0"), 7.0, 0.4)
			if perfect: views[e.from].punch(-Vector2(out.x, out.z), 1.6)
			hud.say("PERFECT PARRY" if perfect else "Parry", who.pos, Hud.GOLD if perfect else Hud.PARCHMENT, 32 if perfect else 22)
			arena.excite(0.35 if perfect else 0.1)
		"perfect_dodge":
			if mine:
				stats.dodges += 1
				_cinematic(who, 0.16, 0.42, 0.3)
			hud.say("PERFECT DODGE", who.pos, Color("bfe3ff"), 30)
			arena.excite(0.3)
		"dodge": Fx.burst(self, Vector3(who.pos.x, 0.1, who.pos.y), Vector3.UP, 12, 0.06, Color("c9a26b"), 2.0, 0.5)
		"broken":
			_shake = maxf(_shake, 0.2)
			if mine: hud.say("GUARD BROKEN", who.pos, Color("ff6a55"), 32)
			arena.excite(0.3)
		"death":
			_shake = 0.3
			var last := sim.winner() != 0
			_cinematic(who, 0.1 if last else 0.2, 0.85 if last else 0.3, 0.5 if last else 0.25, true)
			arena.excite(0.7)
			if menu.settings.blood: arena.stain(who.pos, 0.55)


func _cinematic(on: Fighter, scale: float, hold: float, ease_out: float, force := false) -> void:
	_spotlight = on
	slowmo.trigger(scale, hold, ease_out, force)


func _stop(e: Dictionary, time: float) -> void:
	views[e.who].hit_stop(time, 0.035)
	if e.from: views[e.from].hit_stop(time)


func _process(delta: float) -> void:
	delta /= maxf(Engine.time_scale, 0.01)   # camera and shake run on real time
	if running: slowmo.update(delta)
	hud.locked = local.locked
	hud.visible = not menu.visible or ending >= 0.0
	var at: Vector3 = views[me.id].position
	var foe := sim.nearest_enemy(me)
	if foe:
		var gap: Vector3 = views[foe.id].position - at
		at += gap.limit_length(6.0) * 0.3
	if _spotlight: at = at.lerp(views[_spotlight.id].position.lerp(views[me.id].position, 0.35), slowmo.punch)
	camera.fov = lerpf(42.0, 29.0, slowmo.punch)
	_focus = _focus.lerp(at, 1.0 - exp(-9.0 * delta))
	_shake = move_toward(_shake, 0.0, delta * 0.9)
	var jolt := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * (_shake if menu.settings.shake else 0.0)
	camera.position = _focus + Vector3(0, 8.4, 7.8) + jolt
	camera.look_at(_focus + Vector3(0, 0.7, 0) + jolt)
	if _demo >= 0: _demo_step()


func _demo_step() -> void:
	if _shots != "" and running and (sim.time > _shot_at or (sim.time > _shot_at - 1.0 and sim.fighters.any(func(f: Fighter) -> bool: return f != me and f.attack_phase() == 0 and f.state_time > f.windup() * 0.6 and f.attack.intent != "white"))):
		_shot_at = sim.time + 1.3
		_capture("fight%d_%04.1f" % [_demo, sim.time])
	if _shots != "" and running and sim.fighters.any(func(f: Fighter) -> bool: return f.state in [Fighter.State.DOWN, Fighter.State.DEAD] and f.state_time < 1.3) and sim.time > _fall_at:
		_fall_at = sim.time + 0.2
		_capture("fall%d_%05.2f" % [_demo, sim.time])
	if _shots != "" and slowmo.punch > 0.55 and Time.get_ticks_msec() > _slow_at:
		_slow_at = Time.get_ticks_msec() + 110
		_capture("slow%d_%06.3f" % [_demo, sim.time])
	if not running and ending > 2.4:
		_demo = -1
		if _shots != "": await _capture("result")
		print("demo finished: won=%s time=%.1f fps=%d" % [me.alive(), sim.time, Engine.get_frames_per_second()])
		get_tree().quit()


func _capture(label: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_shots.path_join(label + ".png"))
