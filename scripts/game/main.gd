extends Node3D
## Runs a fight: gathers inputs, steps the simulation (or follows the host), shows events.
## Automated run: godot --path . -- --demo=<fight index> [--shots=<folder>] [--host=<players> --codefile=<path> | --join=<code>]

const SNAP_EVERY := 2   ## physics ticks between snapshots
const LOAD_LIMIT := 20.0   ## seconds to wait for a connected player who never finishes loading
const COUNTDOWN := 2.4
const START_X := [0.0, -1.8, 1.8, 3.6]

var sim: CombatSim
var me: Fighter
var brains: Dictionary = {}
var views: Dictionary = {}
var fight_index := 0
var running := false     ## the fight is advancing
var ending := -1.0
var loading := false     ## built, waiting for everyone to be ready
var _load_time := 0.0
var _count := 0.0        ## countdown before the first move
var stats := {}
var arena := Arena.new()
var camera := Camera3D.new()
var hud := Hud.new()
var menu := Menu.new()
var local := LocalInput.new()
var session := Session.new()
var client: ClientView   ## set only while playing in someone else's game
var bot: PlayerBot
var slowmo := SlowMo.new()
var tutorial: Tutorial     ## set only in the practice fight
var _spotlight: Fighter
var _shake := 0.0
var _focus := Vector3.ZERO
var run_boons: Array = []    ## host or solo: my rewards so far this run
var beaten: Dictionary = {}  ## fights already rewarded this lap
var lap := 0
var _offers: Array = []      ## my slot machine result, until I choose
var _picked: Array = []      ## client: chosen since this fight began
var _rng := RandomNumberGenerator.new()
var _shields: Dictionary = {}   ## thrown shields in the air, by owner
var _roster_now: Array = []
var _peer_fighter: Dictionary = {}   ## host: peer -> fighter id
var _outbox: Array = []
var _tick := 0
var _stamp := 0
var _demo := -1
var _demo_players := 1
var _demo_drop := -1.0
var _demo_next := -1       ## test: go straight on to this fight afterwards
var _demo_wait := 0.0
var _demo_load_lag := 0.0   ## test: pretend this computer loads slowly
var _shots := ""
var _shot_at := 1.0
var _fall_at := 0.0
var _slow_at := 0


func _ready() -> void:
	add_child(arena)
	camera.fov = 42.0
	add_child(camera)
	add_child(session)
	var layer := CanvasLayer.new()
	add_child(layer)
	hud.camera = camera
	layer.add_child(hud)
	menu.player_name = session.my_name
	menu.style = session.my_style
	menu.style_chosen.connect(session.set_style)
	layer.add_child(menu)
	_rng.randomize()
	menu.fight_chosen.connect(_new_run)
	menu.run_continued.connect(start)
	menu.tutorial_pressed.connect(_start_tutorial)
	menu.lap_pressed.connect(func() -> void:
		lap += 1
		beaten.clear()
		start(0))
	session.slots.connect(func(offers: Array) -> void:
		_offers = offers
		if ending > 2.4 or ending < 0.0: _show_result())
	session.picks_changed.connect(_refresh_result)
	menu.resumed.connect(_resume)
	menu.left.connect(_leave)
	menu.name_changed.connect(session.save_name)
	menu.host_pressed.connect(func() -> void:
		menu.message("CONNECTING", "Opening a room...")
		session.host())
	menu.join_pressed.connect(func(code: String) -> void:
		menu.message("CONNECTING", "Joining " + code + "...")
		session.join(code))
	menu.lobby_pressed.connect(func() -> void:
		session.to_lobby()
		_show_lobby())
	menu.setting_changed.connect(func(id: String, on: bool) -> void:
		if id == "intent": hud.show_intent = on
		if id == "slowmo": slowmo.enabled = on)
	session.lobby_changed.connect(func() -> void:
		if not running and not loading and _count <= 0.0 and ending < 0.0 and _offers.is_empty(): _show_lobby()
		else: _refresh_result())
	session.sent_to_lobby.connect(_show_lobby)
	session.ended.connect(func(reason: String) -> void:
		_stop_fight()
		menu.message("DISCONNECTED", reason))
	session.fight_started.connect(_join_fight)
	session.snapshot.connect(func(stamp: int, time: float, fighters: Array, ack: int, own: Array, events: Array) -> void:
		if client and stamp == _stamp: client.receive(time, fighters, ack, own, events))
	session.go.connect(_on_go)
	session.rejoined.connect(func(peer: int) -> void:
		if running or loading or _count > 0.0: session.relay.send(peer, ["start", fight_index, _roster_now, session.players[peer].fighter, _stamp]))
	_build(roster(0, ["You"], [session.my_style]), 1)
	menu.title()
	_read_arguments()


func _show_lobby() -> void:
	_stop_fight()
	menu.lobby(session.code, session.lobby, session.hosting())


func _stop_fight() -> void:
	_end_tutorial()
	running = false
	loading = false
	_count = 0.0
	hud.big = ""
	hud.note = ""
	ending = -1.0
	_offers = []
	client = null
	slowmo.reset()


func _leave() -> void:
	session.leave()
	_stop_fight()
	menu.title()


## Everyone in a fight, as plain data that can be sent to other players.
static func roster(index: int, names: Array, styles: Array, boons: Array = [], laps := 0) -> Array:
	var fight: Dictionary = DB.fights()[index]
	var out: Array = []
	for i in names.size():
		out.append({"kind": styles[i], "team": 1, "pos": Vector2(START_X[i], 5.0 + absf(START_X[i]) * 0.2), "yaw": 0.0,
			"name": names[i], "cloth": Session.CLOTHS[i], "health": 1.0, "power": 1.0,
			"boons": boons[i] if i < boons.size() else []})
	var foes: Array = fight.enemies + fight.extra.slice(0, names.size() - 1)
	var health := (1.0 + float(fight.get("health_per_player", 0.0)) * (names.size() - 1)) * (1.0 + 0.4 * laps)
	for i in foes.size():
		out.append({"kind": foes[i], "team": 2, "pos": Vector2(i * 2.6 - (foes.size() - 1) * 1.3, -4), "yaw": PI,
			"name": "", "cloth": "", "health": health, "power": 1.0 + 0.15 * laps, "boons": []})
	return out


static func make_sim(people: Array) -> CombatSim:
	var made := CombatSim.new()
	var heroes := 0
	for r: Dictionary in people:
		var f := made.add(r.kind, r.team, r.pos, r.yaw)
		f.def.health *= float(r.health)
		f.health = f.max_health()
		f.power = float(r.get("power", 1.0))
		f.take_boons(r.get("boons", []))
		if r.name != "": f.def.name = r.name
		if r.cloth != "": f.def.look.cloth = r.cloth
		if r.team == 1: heroes += 1
	made.max_attackers = 1 + floori(heroes / 2.0)
	return made


func _build(people: Array, my_id: int) -> void:
	for id: int in _shields.keys(): _catch_shield(id)
	for v: Node in views.values(): v.queue_free()
	views.clear()
	brains.clear()
	arena.clear_stains()
	_roster_now = people
	sim = make_sim(people)
	me = sim.by_id(my_id)
	for f in sim.fighters:
		var v := FighterView.new()
		add_child(v)
		v.setup(f)
		views[f.id] = v
		v.everyone = views
	_offers = []
	_picked = []
	hud.sim = sim
	hud.me = me
	hud.note = ""
	local.locked = null
	ending = -1.0
	_spotlight = null
	slowmo.reset()
	slowmo.online = session.online()
	stats = {"parries": 0, "dodges": 0, "taken": 0.0, "dealt": 0.0}


## From the title screen or lobby: everyone starts with nothing.
func _new_run(index: int) -> void:
	run_boons = []
	beaten.clear()
	lap = 0
	session.clear_boons()
	start(index)


## Solo, or as host.
func start(index: int) -> void:
	_end_tutorial()
	client = null
	fight_index = index
	var names: Array = [session.my_name if session.online() else "You"]
	var peers: Array = session.gather() if session.hosting() else []
	if session.hosting(): session.settle_choices()
	var styles: Array = [session.my_style]
	var boons: Array = [run_boons.duplicate()]
	for peer: int in peers:
		names.append(session.players[peer].name)
		styles.append(session.players[peer].style)
		boons.append(session.players[peer].boons.duplicate())
	_build(roster(index, names, styles, boons, lap), 1)
	_peer_fighter.clear()
	for i in peers.size():
		_peer_fighter[peers[i]] = i + 2
		sim.by_id(i + 2).remote = true
	for f in sim.fighters:
		if f.team == 2: brains[f.id] = Brain.new(f, randi())
	_stamp = randi()
	_outbox.clear()
	if session.hosting():
		session.stamp_now = _stamp
		session.begin_fight(index, _roster_now, _peer_fighter, _stamp)
	_begin()


func _start_tutorial() -> void:
	_stop_fight()
	fight_index = 0
	_build(roster(0, ["You"], [session.my_style]), 1)
	tutorial = Tutorial.new(me, sim.by_id(2))
	hud.lesson = tutorial
	hud.show_intent = true
	_next_lesson(0)


## Shows the card for a lesson with the fight frozen, or finishes.
func _next_lesson(index: int) -> void:
	running = false
	slowmo.reset()
	tutorial.begin(index)
	if tutorial.finished():
		_stop_fight()
		menu.tutorial_done()
	else: menu.lesson(tutorial, _resume, _next_lesson.bind(index + 1))


func _end_tutorial() -> void:
	tutorial = null
	hud.lesson = null
	hud.show_intent = menu.settings.intent


func _join_fight(index: int, people: Array, my_id: int, stamp: int) -> void:
	fight_index = index
	_stamp = stamp
	_build(people, my_id)
	client = ClientView.new()
	client.setup(sim, me)
	_begin()


## Solo fights start at once. Online, nobody moves until everyone has loaded.
func _begin() -> void:
	menu.hide()
	running = not session.online()
	loading = session.online()
	_load_time = 0.0
	_count = 0.0
	hud.note = "Waiting for everyone to load..." if loading else ""
	if client: _report_when_loaded(_stamp)
	if _demo >= 0: bot = PlayerBot.new(me, 0.85, 4 + me.id)


## Loaded means the arena and fighters have really been drawn a few times, not just created.
func _report_when_loaded(stamp: int) -> void:
	if _demo_load_lag > 0.0: await get_tree().create_timer(_demo_load_lag).timeout
	for i in 6: await get_tree().process_frame
	if client and stamp == _stamp: session.report_ready(stamp)


func _host_wait(delta: float) -> void:
	_load_time += delta
	var late := session.still_loading()
	hud.note = "Waiting for " + ", ".join(late) + "..." if not late.is_empty() else ""
	if _load_time < 0.15 or (not late.is_empty() and _load_time < LOAD_LIMIT): return
	session.send_go(COUNTDOWN)
	_on_go(_stamp, COUNTDOWN)


func _on_go(stamp: int, count: float) -> void:
	if not loading or stamp != _stamp: return
	loading = false
	hud.note = ""
	_count = count
	if count <= 0.0: running = true


func _countdown(delta: float) -> void:
	_count -= delta
	hud.big = str(ceili(_count / COUNTDOWN * 3.0)) if _count > 0.0 else ""
	if _count <= 0.0:
		running = true
		if _demo >= 0: print("fight starts at %d" % (Time.get_unix_time_from_system() * 1000.0))
		arena.excite(0.6)
		hud.say("FIGHT!", Vector2(0, 0), Hud.GOLD, 60)


func _resume() -> void:
	running = true
	menu.paused = false
	menu.hide()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and menu.visible and menu.back.is_valid(): menu.back.call()
	elif tutorial and running and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_T: _next_lesson(tutorial.at + 1)
	elif event.is_action_pressed("ui_cancel") and ending < 0.0:
		if menu.visible and menu.paused: _resume()
		elif running:
			if not session.online():
				running = false
				slowmo.reset()
			menu.pause(session.online())
	elif running and not menu.visible: local.handle(event, me, sim)


func _my_input(delta: float) -> FighterInput:
	if ending >= 0.0 or not me.alive(): return FighterInput.new()
	if bot: return bot.think(delta, sim)
	if menu.visible:
		var still := FighterInput.new()
		still.yaw = me.yaw
		return still
	return local.read(me, sim, camera)


func _physics_process(delta: float) -> void:
	if loading and session.hosting(): _host_wait(delta)
	elif _count > 0.0: _countdown(delta)
	if session.hosting() and ending > 2.4: session.tick_choices(delta)
	if not running: return
	if session.hosting(): _admit_returning()
	if client: _follow_host(delta)
	else: _run_fight(delta)
	if tutorial and tutorial.ready_for_next(): _next_lesson(tutorial.at + 1)
	if running: hud.note = "You have fallen. Your companions fight on." if not me.alive() and ending < 0.0 and sim.winner() == 0 else ""
	if ending < 0.0 and sim.winner() != 0:
		ending = 0.0
		arena.excite(1.0)
		for f in sim.fighters:
			if f.alive() and f.team == me.team: views[f.id].victorious = true
	if ending >= 0.0:
		ending += delta
		if ending > 2.4:
			running = false
			slowmo.reset()
			if sim.winner() == me.team and not client and not beaten.has(fight_index):
				beaten[fight_index] = true
				_offers = Boons.roll(_rng)
				if session.hosting(): session.offer_all(_rng)
			_show_result()


## The slot machine first, if there is a reward to choose, then the result.
func _show_result() -> void:
	if not _offers.is_empty():
		menu.slots(_offers, _choose)
		return
	menu.result(sim.winner() == me.team, fight_index, "Damage dealt %d     Damage taken %d     Perfect parries %d     Perfect dodges %d" % [
		stats.dealt, stats.taken, stats.parries, stats.dodges], session.role,
		me.boons + _picked if client else run_boons, session.choosing() if session.hosting() else [])


func _refresh_result() -> void:
	if ending > 2.4 and not running and _offers.is_empty(): _show_result()


func _choose(index: int) -> void:
	if index >= _offers.size(): return
	if client:
		_picked.append(_offers[index])
		session.relay.send(1, ["pick", index])
	elif session.role == Session.Role.CLIENT: session.relay.send(1, ["pick", index])   # rejoined after the fight
	else: run_boons.append(_offers[index])
	_offers = []
	if ending > 2.4: _show_result()
	else: _show_lobby()


## Someone who reconnected mid-fight joins as soon as they have loaded, without a countdown.
func _admit_returning() -> void:
	for peer: int in session.players:
		var p: Dictionary = session.players[peer]
		if p.online and p.ready and p.get("admitted", 0) != _stamp:
			p.admitted = _stamp
			session.relay.send(peer, ["go", _stamp, 0.0])


func _run_fight(delta: float) -> void:
	var inputs := {me.id: _my_input(delta)}
	for id: int in brains: inputs[id] = brains[id].think(delta, sim)
	# A returning player gets a new peer number but keeps their fighter.
	for peer: int in session.players:
		var id: int = session.players[peer].fighter
		if id == 0: continue
		var f := sim.by_id(id)
		inputs[id] = session.next_input(peer)
		if ending >= 0.0: inputs[id] = FighterInput.new()
		f.view_time = clampf(session.players[peer].view, sim.time - CombatSim.MAX_LAG, sim.time)
	if tutorial: inputs[tutorial.partner.id] = tutorial.think(delta)
	sim.step(delta, inputs)
	var events := sim.take_events()
	if tutorial: tutorial.watch(events)
	for e in events: _show(e)
	if not session.hosting(): return
	_outbox.append_array(events)
	_tick += 1
	if _tick % SNAP_EVERY != 0: return
	var everyone: Array = sim.fighters.map(func(f: Fighter) -> Array: return f.values())
	for peer: int in session.players:
		var p: Dictionary = session.players[peer]
		if p.online and p.ready and int(p.fighter) != 0:
			session.send_snapshot(peer, _stamp, sim.time, everyone, sim.by_id(p.fighter).values(true), _outbox)
	_outbox.clear()


func _follow_host(delta: float) -> void:
	for e: Dictionary in client.advance(delta): _show(e)
	sim.time = client.time
	if client.latest <= 0.0: return
	var input := _my_input(delta)
	session.send_input(_stamp, client.act(delta, input), client.time, input)


func _show(e: Dictionary) -> void:
	var who := sim.by_id(e.who)
	var from := sim.by_id(e.from)
	var view: FighterView = views[e.who]
	var mine := who == me
	var by_me := from == me
	var out := Vector3.UP
	var contact := Vector3(who.pos.x, 1.2, who.pos.y)
	if from:
		var d := (who.pos - from.pos).normalized()
		out = Vector3(d.x, 0.5, d.y)
		contact -= Vector3(d.x, 0, d.y) * 0.4
	match e.type:
		"hit":
			var big: bool = e.heavy
			if mine: stats.taken += e.amount
			elif by_me: stats.dealt += e.amount
			view.rig.flash(Color(1, 0.9, 0.8) if not mine else Color(1, 0.2, 0.1))
			view.punch(Vector2(out.x, out.z), 2.0 if big else 1.0)
			_stop(e, 0.09 if big else 0.04)
			_shake = maxf(_shake, 0.22 if big else (0.16 if mine else 0.09))
			if menu.settings.blood:
				Fx.burst(self, contact, out, 26 if big else 14, 0.05, Color("7a0f0a"), 5.5 if big else 3.8, 0.6)
				arena.stain(who.pos + Vector2(out.x, out.z) * randf_range(0.2, 1.0), randf_range(0.1, 0.32 if big else 0.2))
			Fx.burst(self, Vector3(who.pos.x, 0.1, who.pos.y), out, 8, 0.05, Color("c9a26b"), 2.2, 0.5)
			hud.say(("CRITICAL %d" if e.crit else "%d") % e.amount, who.pos, Hud.GOLD if e.crit else (Color("ff6a55") if mine else Hud.PARCHMENT), 34 if e.crit else 24)
			if e.crit and by_me: _cinematic(who, 0.2, 0.22, 0.25)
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
		"burn":
			Fx.burst(self, contact + Vector3(0, 0.2, 0), Vector3.UP, 10, 0.05, Color("ff7a1c"), 2.6, 0.5, 1.5)
			if by_me: stats.dealt += e.amount
			hud.say("%d" % e.amount, who.pos, Color("ff8c33"), 18)
		"defied":
			hud.say("DEFIES DEATH", who.pos, Boons.COLORS[3], 40)
			Fx.ring(self, who.pos, 2.0, Boons.COLORS[3])
			arena.excite(0.8)
		"braced":
			if not mine: hud.say("BRACED", who.pos, FighterView.INTENT.blue, 22)
		"impaled":
			hud.say("IMPALED", who.pos, Color("3fd6c4"), 32)
			Fx.burst(self, contact, out, 22, 0.05, Color("7a0f0a"), 4.5, 0.6)
			_stop(e, 0.08)
			arena.excite(0.5)
			if by_me: _cinematic(who, 0.35, 0.18, 0.2)
		"snared":
			hud.say("SNARED", who.pos, FighterView.INTENT.purple, 28)
			arena.excite(0.3)
		"net": _fly_net(e)
		"shield_out":
			if _shields.has(e.who): _shields[e.who].node.queue_free()
			var disc := Fx.shield_disc(Color(who.def.look.cloth))
			add_child(disc)
			disc.position = Vector3(e.pos.x, 1.2, e.pos.y)
			_shields[e.who] = {"node": disc, "to": e.pos + e.dir * e.range, "home": false}
			view.rig.shield.hide()
		"shield_hop":
			if _shields.has(e.who):
				_shields[e.who].to = e.to
				Fx.burst(self, Vector3(e.pos.x, 1.2, e.pos.y), Vector3.UP, 14, 0.04, Color("fff0c0"), 5.0, 0.3)
		"shield_back":
			if _shields.has(e.who): _shields[e.who].home = true
		"bowled":
			view.punch((who.pos - from.pos).normalized(), 1.6)
			hud.say("BOWLED OVER", who.pos, Hud.GOLD, 24)
			arena.excite(0.4)
		"ult":
			hud.say(String(who.def.ult_name).to_upper(), who.pos, Color("ff9a2e"), 40)
			arena.excite(0.8)
			if mine: _cinematic(who, 0.25, 0.3, 0.2, not session.online())
		"slam":
			Fx.ring(self, who.pos, e.size, Color("c9a26b"))
			_shake = maxf(_shake, 0.28)
		"dodge": Fx.burst(self, Vector3(who.pos.x, 0.1, who.pos.y), Vector3.UP, 12, 0.06, Color("c9a26b"), 2.0, 0.5)
		"broken":
			_shake = maxf(_shake, 0.2)
			if mine: hud.say("GUARD BROKEN", who.pos, Color("ff6a55"), 32)
			arena.excite(0.3)
		"death":
			_shake = 0.3
			var foes := sim.fighters.filter(func(f: Fighter) -> bool: return f.team == who.team and f.alive() and f != who)
			var last: bool = foes.is_empty()
			if last: _cinematic(who, 0.1, 0.85, 0.5, true)
			elif by_me: _cinematic(who, 0.2, 0.3, 0.25, not session.online())
			arena.excite(0.7)
			if menu.settings.blood: arena.stain(who.pos, 0.55)


func _move_shields(delta: float) -> void:
	for id: int in _shields.keys():
		var s: Dictionary = _shields[id]
		var to: Vector2 = sim.by_id(id).pos if s.home else s.to
		var goal := Vector3(to.x, 1.2, to.y)
		s.node.position = s.node.position.move_toward(goal, CombatSim.NET_SPEED * 1.3 * delta)
		s.node.rotation.y += delta * 26.0
		if s.home and s.node.position.distance_to(goal) < 0.4: _catch_shield(id)


func _catch_shield(id: int) -> void:
	_shields[id].node.queue_free()
	_shields.erase(id)
	if views.has(id): views[id].rig.shield.show()


func _fly_net(e: Dictionary) -> void:
	var view: FighterView = views[e.who]
	var net := Fx.net_mesh(0.5, 0.35)
	add_child(net)
	net.position = Vector3(e.pos.x, 1.3, e.pos.y)
	var to: Vector2 = e.pos + e.dir * e.range
	var time: float = e.range / CombatSim.NET_SPEED
	for f in sim.fighters:   # stop at the first body in its way
		if f.team == view.fighter.team or not f.alive(): continue
		var along: float = (f.pos - e.pos).dot(e.dir)
		if along > 0.0 and along < e.pos.distance_to(to) and absf((f.pos - e.pos).cross(e.dir)) < f.body() + 0.45:
			to = e.pos + e.dir * along
			time = along / CombatSim.NET_SPEED
	var t := create_tween().set_parallel()
	t.tween_property(net, "position", Vector3(to.x, 0.9, to.y), time)
	t.tween_property(net, "rotation:y", 9.0, time)
	t.tween_property(net, "scale", Vector3.ONE * 1.9, time)
	t.chain().tween_callback(net.queue_free)
	if view.rig.net_bundle:
		view.rig.net_bundle.hide()
		var back := view.create_tween()   # ends with the view, so a new fight cannot trip over it
		back.tween_interval(DB.attack("net_throw").cooldown)
		back.tween_callback(view.rig.net_bundle.show)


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
	hud.visible = not menu.visible or ending >= 0.0 or menu.paused
	var eyes := me
	if not me.alive() and sim.winner() == 0:   # watch a companion
		for f in sim.fighters:
			if f.team == me.team and f.alive(): eyes = f
	var at: Vector3 = views[eyes.id].position
	var foe := sim.nearest_enemy(eyes)
	if foe:
		var gap: Vector3 = views[foe.id].position - at
		at += gap.limit_length(6.0) * 0.3
	if _spotlight: at = at.lerp(views[_spotlight.id].position.lerp(views[eyes.id].position, 0.35), slowmo.punch)
	camera.fov = lerpf(42.0, 29.0, slowmo.punch)
	_focus = _focus.lerp(at, 1.0 - exp(-9.0 * delta))
	_shake = move_toward(_shake, 0.0, delta * 0.9)
	var jolt := Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * (_shake if menu.settings.shake else 0.0)
	var near_wall := maxf(0.0, _focus.z - 3.5)   # rise over the bottom wall so the crowd never hides the fight
	camera.position = _focus + Vector3(0, 8.4 + near_wall * 0.35, 7.8 - near_wall * 0.85) + jolt
	camera.look_at(_focus + Vector3(0, 0.7, 0) + jolt)
	for v: FighterView in views.values():
		v.guide = v.fighter == me and (menu.settings.reach or tutorial != null) and running
	_move_shields(delta * Engine.time_scale)
	if _demo >= 0: _demo_step()


func _read_arguments() -> void:
	var hosting := false
	var code_file := ""
	var join := ""
	for arg in OS.get_cmdline_user_args():
		var value := arg.get_slice("=", 1)
		if arg.begins_with("--demo="): _demo = int(value)
		if arg.begins_with("--shots="): _shots = value
		if arg.begins_with("--drop="): _demo_drop = float(value)
		if arg.begins_with("--codefile="): code_file = value
		if arg.begins_with("--join="): join = value
		if arg.begins_with("--style=") and value in DB.STYLES: session.my_style = value
		if arg.begins_with("--next="): _demo_next = int(value)
		if arg.begins_with("--loadlag="): _demo_load_lag = float(value)
		if arg.begins_with("--host="):
			hosting = true
			_demo_players = int(value)
	if _demo < 0: return
	if hosting:
		session.host()
		while session.code == "" or session.lobby.is_empty(): await get_tree().process_frame
		var out := FileAccess.open(code_file, FileAccess.WRITE)
		out.store_string(session.code)
		out.close()
		while session.lobby.size() < _demo_players: await get_tree().process_frame
		await get_tree().create_timer(0.4).timeout
		if _shots != "": await _capture("lobby")
		start(_demo)
	elif join != "": session.join(join)
	else:
		await get_tree().create_timer(0.6).timeout
		if _shots != "": await _capture("menu")
		start(_demo)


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
	if _demo_drop > 0.0 and client and client.time > _demo_drop:   # test: lose the connection and come back
		_demo_drop = -1.0
		var code := session.code
		session.leave()
		_stop_fight()
		await get_tree().create_timer(0.5).timeout
		session.join(code)
		print("reconnecting")
	if menu.machine:
		menu.machine.auto = true
		_demo_wait = 0.0
		if _shots != "" and Time.get_ticks_msec() > _slow_at:
			_slow_at = Time.get_ticks_msec() + 500
			_capture("slots_%d" % (Time.get_ticks_msec() / 100))
	if not running and ending > 2.4: _demo_wait += get_process_delta_time()
	if _demo_wait < 1.5 or not session.choosing().is_empty(): return
	if not running and ending > 2.4 and _demo_next >= 0:
		_demo_wait = 0.0
		var next := _demo_next
		_demo_next = -1
		ending = -1.0
		if client: return
		await get_tree().create_timer(1.0).timeout
		start(next)
	elif not running and ending > 2.4:
		_demo = -1
		if _shots != "": await _capture("result")
		print("demo finished: won=%s alive=%s time=%.1f dealt=%d taken=%d parries=%d dodges=%d fighters=%d boons=%s" % [
			sim.winner() == me.team, me.alive(), sim.time, stats.dealt, stats.taken, stats.parries, stats.dodges, sim.fighters.size(), me.boons + _picked])
		await get_tree().create_timer(2.0).timeout
		get_tree().quit()


func _capture(label: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_shots.path_join(label + ".png"))
