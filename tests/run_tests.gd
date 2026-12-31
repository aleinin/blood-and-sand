extends SceneTree
## godot --headless --path . --script res://tests/run_tests.gd

const DT := 1.0 / 60.0
var passed := 0
var failed := 0


func check(ok: bool, label: String) -> void:
	if ok: passed += 1
	else:
		failed += 1
		print("FAIL: ", label)


func duel(enemy := "tiro", gap := 1.5, hero := "player") -> CombatSim:
	var sim := CombatSim.new()
	sim.add(hero, 1, Vector2(0, gap), 0.0)
	sim.add(enemy, 2, Vector2.ZERO, PI)
	return sim


func inp(want := "", block := false, yaw := 0.0) -> FighterInput:
	var i := FighterInput.new()
	i.want = want
	i.block = block
	i.yaw = yaw
	return i


func types(sim: CombatSim) -> Array:
	return sim.events.map(func(e: Dictionary) -> String: return e.type)


## Enemy (id 2) throws one attack; `react` gives the player's input for each time-to-impact.
func exchange(attack: String, react: Callable, time := 2.0) -> CombatSim:
	var sim := duel("bull" if attack.begins_with("bull") else "tiro")
	var first := true
	for n in int(time / DT):
		var e := sim.by_id(2)
		var left: float = DB.attack(attack).windup - (e.state_time if e.state == Fighter.State.ATTACK else 0.0)
		sim.step(DT, {1: react.call(left), 2: inp(attack if first else "", false, PI)})
		first = false
	return sim


func _initialize() -> void:
	_run.call_deferred()   # nodes need a live tree


func _run() -> void:
	var style := "player"
	var only := ""   # --only=rules or --only=<fight id>, so parts can run side by side
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="): only = arg.get_slice("=", 1)
		if arg.begins_with("--style="): style = arg.get_slice("=", 1)
	if only in ["", "rules"]:
		test_data()
		test_patterns()
		test_defence()
		test_offence()
		test_blades()
		test_commitment()
		test_turns()
		test_styles()
		test_ready()
		test_boons()
		test_zones()
		test_new_moves()
		test_tutorial()
		test_limits()
		test_network_state()
		test_ragdoll()
		test_lag()
		test_bad_input()
	if only in ["", "identity"]: test_identity()
	if only in ["", "coop"]: test_coop()
	if not only in ["rules", "coop", "identity"]: test_balance(only, style)
	print("%d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func test_data() -> void:
	for id: String in DB.attack_ids():
		var a := DB.attack(id)
		check(a.next == "" or not DB.attack(a.next).is_empty(), id + " next exists")
		if id.begins_with("tiro") or id.begins_with("bull") or id.begins_with("quick"):
			check(a.windup >= 0.45, id + " gives at least 450 ms of warning")
	for fight: Dictionary in DB.fights():
		for kind: String in fight.enemies:
			var ai: Dictionary = DB.fighter(kind).ai
			for p: Array in ai.cycle + ai.get("enraged_cycle", []) + ai.reactions.values():
				for a: String in p: check(not DB.attack(a).is_empty(), a + " exists")


func test_patterns() -> void:
	for kind: String in ["tiro", "quick", "bull"]:
		var sim := duel(kind, 3.0)
		var brain := Brain.new(sim.by_id(2), 1)
		var seen: Array = []
		for n in 6: seen.append(brain._choose(sim.by_id(1), 3.0, Vector2.DOWN, sim))
		check(seen.slice(0, 3) == seen.slice(3, 6), kind + " repeats a learnable cycle")
		check(seen[0] != seen[1], kind + " cycle has variety")


func test_defence() -> void:
	var idle := func(_l: float) -> FighterInput: return inp()
	check(exchange("tiro_slash", idle).by_id(1).health < 140.0, "standing still gets hit")
	var parry := exchange("tiro_slash", func(l: float) -> FighterInput: return inp("", l < 0.08))
	check("perfect_parry" in types(parry), "late block is a perfect parry")
	check(parry.by_id(1).health == 140.0 and parry.by_id(2).posture > 0.0, "parry protects and hurts posture")
	var held := exchange("tiro_slash", func(_l: float) -> FighterInput: return inp("", true))
	check("block" in types(held) and held.by_id(1).health == 140.0, "held block absorbs a normal attack")
	var red := exchange("bull_spin", func(_l: float) -> FighterInput: return inp("", true))
	check(red.by_id(1).health < 140.0, "red attacks ignore block")
	var dodge := exchange("tiro_slash", func(l: float) -> FighterInput: return inp("dodge" if l < 0.03 and l > 0.0 else ""))
	check("perfect_dodge" in types(dodge) and dodge.by_id(1).health == 140.0, "late dodge is a perfect dodge")
	var away := exchange("tiro_slash", func(_l: float) -> FighterInput: return inp("", true, PI))
	check(away.by_id(1).health < 140.0, "block does not cover the back")


func test_offence() -> void:
	var sim := duel()
	for n in 90: sim.step(DT, {1: inp("light"), 2: inp("", false, PI)})
	check(sim.by_id(2).health < DB.fighter("tiro").health, "light attack connects in reach")
	check(sim.by_id(1).attack_serial >= 2, "light attacks chain")
	var far := duel("tiro", 6.0)
	for n in 40: far.step(DT, {1: inp("light")})
	check(far.by_id(2).health == DB.fighter("tiro").health, "attack misses out of reach")
	var behind := duel()
	behind.by_id(1).yaw = PI
	for n in 30: behind.step(DT, {1: inp("light", false, PI)})
	check(behind.by_id(2).health == DB.fighter("tiro").health, "attack misses when facing away")
	var charge := duel()
	for n in 80:
		var i := inp("light" if n == 0 else "")
		i.hold = n < 65
		charge.step(DT, {1: i})
	check(charge.by_id(1).attack_id == "gladius_charged" and charge.by_id(2).health <= DB.fighter("tiro").health - 44.0, "held attack charges")
	var feint := duel()
	for n in 40: feint.step(DT, {1: inp("light" if n == 0 else "", n in [1, 2, 3])})
	check(feint.by_id(2).health == DB.fighter("tiro").health, "early windup cancels into block")


## The drawn weapon and the hit test must be the same thing, for every version of every move.
func test_blades() -> void:
	for kind: String in DB.STYLES + ["tiro", "quick", "bull"]:
		var d := DB.fighter(kind)
		var ids: Array = d.moves.values() if d.has("moves") else []
		if d.has("ai"):
			for p: Array in d.ai.cycle + d.ai.get("enraged_cycle", []) + d.ai.reactions.values(): ids.append_array(p)
		var rig := Rig.new()
		root.add_child(rig)
		rig.build(d.look)
		var worst := 0.0
		for id: String in ids:
			var a := DB.attack(id)
			check(a.projectile > 0.0 or Blade.reach(d.look, a) > 0.45, "%s %s can hit straight ahead" % [kind, id])
			if not a.limb in ["r", "l"] or a.projectile > 0.0: continue
			for anim: String in a.anims:
				if anim in Poses.SPINS: continue
				for k: int in [0, 8, 24, 48]:
					rig.set_pose(Poses.swing(anim, k / 48.0, d.look.stance), 10.0, 1.0, true, DT)
					var tip: Vector3 = rig.blades[a.limb][1].global_position
					var lines: Array = Blade.bake(d.look, a, anim)[k]
					if tip.y < 1.75 * d.look.height and not lines.is_empty():
						worst = maxf(worst, Vector2(tip.x, tip.z).distance_to(lines[0][1]))
		check(worst < 0.03, "%s: drawn blade matches the hit test (%.3f m apart)" % [kind, worst])
		rig.free()
		for id: String in ids:
			var a := DB.attack(id)
			if a.projectile > 0.0: continue
			var gaps := ""
			var far := Fighter.new().setup(kind, 1, 1, Vector2.ZERO, 0.0).range_of(id)
			for v: int in a.anims.size():
				var g := 0.86
				while g < far * 0.93:
					var sim := CombatSim.new()
					var f := sim.add(kind, 1, Vector2(0, g), 0.0)
					var t := sim.add("tiro" if d.has("moves") else "player", 2, Vector2.ZERO, PI)
					f.attack_serial = v
					f._start_attack(id, sim)
					for n in 110:
						sim.step(DT, {})
						if t.health < t.max_health(): break
					if t.health >= t.max_health(): gaps += " %s@%.1f" % [f.anim(), g]
					g += 0.3
			check(gaps == "", "%s %s misses:%s" % [kind, id, gaps])


func test_commitment() -> void:
	for kind: String in DB.STYLES:
		var sim := duel("tiro", 7.0, kind)
		var p := sim.by_id(1)
		var side := inp("light")
		side.move = Vector2(1, 0)
		sim.step(DT, {1: side})
		var from := p.pos
		side = inp()
		side.move = Vector2(1, 0)
		while p.state == Fighter.State.ATTACK and p.attack_phase() < 2: sim.step(DT, {1: side})
		check(absf(p.pos.x - from.x) < 0.12, kind + ": no walking while swinging (%.2f)" % (p.pos.x - from.x))
		check(from.y - p.pos.y > 0.35, kind + ": swinging steps forward (%.2f)" % (from.y - p.pos.y))
	var late := duel("tiro", 7.0)
	for n in 10: late.step(DT, {1: inp("light" if n == 0 else ("dodge" if n > 5 else ""))})
	check(late.by_id(1).state == Fighter.State.ATTACK, "a swing cannot be called off halfway")
	var stop := duel("tiro", 7.0)
	var run := inp()
	run.move = Vector2(1, 0)
	for n in 30: stop.step(DT, {1: run})
	var x := stop.by_id(1).pos.x
	for n in 30: stop.step(DT, {1: inp()})
	check(stop.by_id(1).pos.x - x < 0.35, "stopping does not slide (%.2f m)" % (stop.by_id(1).pos.x - x))


## Hits interrupt, then the enemy braces and gets a turn. The same protects players.
func test_turns() -> void:
	for kind: String in ["tiro", "quick", "bull"]:
		var sim := duel(kind)
		sim.step(DT, {1: inp("light")})
		var flinched := false
		for n in 25:
			sim.step(DT, {})
			flinched = flinched or sim.by_id(2).state == Fighter.State.STAGGER
		check(flinched, kind + " staggers from a light hit")
		var spam := duel(kind)
		var brain := Brain.new(spam.by_id(2), 3)
		var swings := 0
		for n in 480:
			spam.by_id(1).stamina = 100.0
			spam.by_id(1).health = 100.0
			spam.by_id(2).health = 200.0
			spam.by_id(2).posture = 0.0
			var chase := inp("light")
			var to := spam.by_id(2).pos - spam.by_id(1).pos
			chase.yaw = atan2(-to.x, -to.y)
			chase.move = to.normalized()
			spam.step(DT, {1: chase, 2: brain.think(DT, spam)})
		for e in spam.events:
			if e.type == "attack" and e.who == 2: swings += 1
		check("braced" in types(spam), kind + " braces against mashing: " + str(types(spam).filter(func(t: String) -> bool: return t in ["hit", "block", "braced"])))
		check(swings >= 3, kind + " gets turns against mashing (%d)" % swings)


func test_styles() -> void:
	for kind: String in DB.STYLES:
		var d := DB.fighter(kind)
		check(d.abilities.size() == 3 and DB.attack(d.moves.ult).ult, kind + " has three abilities and an ultimate")
		for want: String in ["a1", "a2", "a3", "ult"]:
			var sim := duel("bull", 1.6, kind)
			var p := sim.by_id(1)
			p.ult = 100.0
			for n in 260: sim.step(DT, {1: inp(want if n == 0 else "")})
			var hits := types(sim).count("hit")
			check(hits > 0, "%s %s lands" % [kind, want])
			if want == "ult":
				check(p.ult < 70.0, kind + " ultimate empties the meter")
				check(hits >= 3, "%s ultimate lands its sequence (%d)" % [kind, hits])
			else:
				p.stamina = 100.0
				check(p.cooldowns.get(d.moves[want], 0.0) >= 0.0 and DB.attack(d.moves[want]).cooldown > 0.0, want + " has a cooldown")
		var empty := duel("tiro", 1.5, kind)
		empty.step(DT, {1: inp("ult")})
		check(empty.by_id(1).state == Fighter.State.MOVE, kind + " ultimate needs a full meter")
	var net := duel("tiro", 4.5, "net")
	for n in 60: net.step(DT, {1: inp("a1" if n == 0 else "")})
	check(net.by_id(2).state == Fighter.State.SNARED, "net tangles at range")
	for foe: String in ["tiro", "bull"]:
		var imp := duel(foe, 2.2, "net")
		var held := false
		var thrown := false
		for n in 110:
			imp.step(DT, {1: inp("a2" if n == 0 else "")})
			held = held or imp.by_id(2).held_by == 1
			thrown = thrown or (held and imp.by_id(2).state == Fighter.State.DOWN)
		check(held and thrown and imp.by_id(2).held_by == 0, foe + " is impaled, then slammed down and let go")
	var miss := duel("tiro", 6.0, "net")
	for n in 60: miss.step(DT, {1: inp("a2" if n == 0 else "")})
	check(miss.by_id(1).state == Fighter.State.MOVE, "a missed impale does not slam")
	var cut := duel("tiro", 2.0, "net")
	for n in 200:
		cut.step(DT, {1: inp("a2" if n == 0 else "")})
		if cut.by_id(2).held_by and cut.by_id(1).state == Fighter.State.ATTACK and cut.by_id(1).attack_id == "harpoon_slam": cut.by_id(1)._enter(Fighter.State.BROKEN)
	check(cut.by_id(2).held_by == 0 and cut.by_id(2).state == Fighter.State.MOVE, "interrupting the spearman frees the victim")
	var parry := exchange("tiro_slash", func(l: float) -> FighterInput: return inp("", l < 0.08))
	var mash := duel()
	for n in 60: mash.step(DT, {1: inp("light")})
	check(parry.by_id(1).ult > mash.by_id(1).ult * 1.5, "one perfect parry charges far more than mashing")


## Nobody starts until every connected player has reported in.
func test_ready() -> void:
	var s := Session.new()
	s.role = Session.Role.HOST
	s.stamp_now = 5
	for peer: int in [2, 3]:
		s.players[peer] = {"name": "P%d" % peer, "token": "", "online": true, "fighter": peer, "ready": false, "style": "player"}
	check(s.still_loading().size() == 2, "waits for both players")
	s._host_receive(2, ["ready", 4])
	check(s.still_loading().size() == 2, "a report about an earlier fight does not count")
	s._host_receive(2, ["ready", 5])
	check(s.still_loading() == ["P3"], "still waits for the slower one")
	s.players[3].online = false
	check(s.still_loading().is_empty(), "does not wait for someone who dropped out")
	s.free()


## The mark on the sand and the hits must agree: stand inside and you are hit, stand clear and you are not.
func test_zones() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var tried := 0
	var off := 0
	for kind: String in DB.STYLES + ["tiro", "quick", "bull"]:
		var d := DB.fighter(kind)
		var ids: Array = d.moves.values() if d.has("moves") else d.ai.cycle.reduce(func(all: Array, c: Array) -> Array: return all + c, []) + d.ai.reactions.values().reduce(func(all: Array, c: Array) -> Array: return all + c, [])
		for id: String in ids:
			var a := DB.attack(id)
			if a.drift > 0.0: continue   # steered by hand
			var inside := 0
			var wrong := ""
			for n in 36:
				var sim := CombatSim.new()
				var f := sim.add(kind, 1, Vector2.ZERO, 0.0)
				f.attack_serial = n
				var foe := "tiro" if d.has("moves") else "player"
				var radius := Blade.body_radius(DB.fighter(foe).look)
				var z := Blade.zone(f, id, f.anim_of(id, n + 1), radius)
				var far: float = 1.0 + a.step + (a.projectile if a.projectile > 0.0 else 2.2)
				var at := Vector2(rng.randf_range(-2.4, 2.4), rng.randf_range(-far, 1.0))
				if at.length() < 0.95: continue
				var t := sim.add(foe, 2, at, PI)
				var full := t.health
				f._start_attack(id, sim)
				for k in 90:
					if f.attack_id != id: break
					sim.step(DT, {})
				var hit := t.health < full
				tried += 1
				var said := Blade.in_zone(z, at)
				if said: inside += 1
				# Right at the rim a few centimetres either way is fair.
				var slack := z.duplicate()
				slack.radius = z.radius + (-0.07 if said else 0.07)
				if hit != said and Blade.in_zone(slack, at) == said: wrong += " %s%s" % [at.snappedf(0.1), " marked but missed" if said else " hit but unmarked"]
			off += wrong.count("(")
			check(wrong.count("(") <= 1, "%s %s mark:%s" % [kind, id, wrong])
	print("marks agreed with hits in %d of %d random positions" % [tried - off, tried])
	check(off * 100 <= tried, "marks are right at least 99% of the time")
	var f := duel("tiro", 6.0).by_id(1)
	check(f.next_move() == "gladius_1", "the mark starts on the first light attack")
	f.riposte = 1.0
	check(f.next_move() == "riposte", "after a block the mark shows the riposte")


func test_new_moves() -> void:
	var rip := exchange("tiro_slash", func(l: float) -> FighterInput: return inp("light" if l < -0.12 and l > -0.16 else "", l > -0.1))
	check(rip.by_id(2).state == Fighter.State.DOWN or rip.by_id(2).health < DB.fighter("tiro").health - 30.0, "block then attack is a riposte")
	var two := CombatSim.new()
	two.add("player", 1, Vector2.ZERO, 0.0)
	two.add("tiro", 2, Vector2(0, -4), PI)
	two.add("quick", 2, Vector2(3, -5.5), PI)
	for n in 120: two.step(DT, {1: inp("a1" if n == 0 else "")})
	check(two.by_id(2).health < two.by_id(2).max_health() and two.by_id(3).health < two.by_id(3).max_health(), "a thrown shield ricochets to a second enemy")
	check("shield_back" in types(two), "the shield comes back")
	var kick := CombatSim.new()
	kick.add("player", 1, Vector2.ZERO, 0.0)
	kick.add("tiro", 2, Vector2(0, -1.4), PI)
	kick.add("quick", 2, Vector2(0, -3.4), PI)
	for n in 60: kick.step(DT, {1: inp("a3" if n == 0 else "")})
	check("bowled" in types(kick), "a kicked enemy bowls over another")
	var cut := duel("bull", 1.5, "dual")
	for n in 100: cut.step(DT, {1: inp("light")})
	check(cut.by_id(1).frenzy >= 3, "dual sword hits build frenzy (%d)" % cut.by_id(1).frenzy)
	cut.by_id(1).receive(cut.by_id(2), cut, DB.attack("bull_swing_1"))
	check(cut.by_id(1).frenzy == 0, "getting hit ends frenzy")
	var floor_it := duel("bull", 3.0, "dual")
	var hits := 0
	for n in 60: floor_it.step(DT, {1: inp("a1" if n == 0 else "")})
	for e in floor_it.events: if e.type == "hit": hits += 1
	check(hits >= 3 and floor_it.by_id(2).state == Fighter.State.DOWN, "pounce pins and stabs (%d hits)" % hits)


## A bot must be able to finish every lesson with every weapon, and nobody may die, however long it takes.
func test_tutorial() -> void:
	for kind: String in DB.STYLES:
		var slowest := 0.0
		var which := ""
		for tries in 8:   # several playing habits: nobody may get stuck
			var sim := CombatSim.new()
			var me := sim.add(kind, 1, Vector2(0, 2), 0.0)
			var t := Tutorial.new(me, sim.add("tiro", 2, Vector2(0, -2), PI))
			var bot := PlayerBot.new(me, 0.8, tries)
			while not t.finished():
				var time := 0.0
				while not t.ready_for_next() and time < 60.0:
					var inputs := {1: bot.think(DT, sim), 2: t.think(DT)}
					sim.step(DT, inputs)
					t.watch(sim.take_events())
					time += DT
				check(t.done, "%s can finish '%s' (try %d)" % [kind, t.lesson().title, tries])
				if time > slowest: which = t.lesson().title
				slowest = maxf(slowest, time)
				t.begin(t.at + 1)
		print("tutorial %s: slowest lesson %.0f s (%s)" % [kind, slowest, which])
	var idle := CombatSim.new()
	var still := idle.add("dual", 1, Vector2(0, 2), 0.0)
	var red := Tutorial.new(still, idle.add("tiro", 2, Vector2(0, -2), PI))
	red.begin(4)
	for n in 60 * 60:
		idle.step(DT, {2: red.think(DT)})
		red.watch(idle.take_events())
	check(still.alive() and not red.done and red.note != "", "standing still never passes or kills, and says why")


func test_boons() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var seen := [0, 0, 0, 0]
	var distinct := true
	for n in 4000:
		var o := Boons.roll(rng)
		distinct = distinct and o[0][0] != o[1][0] and o[1][0] != o[2][0] and o[0][0] != o[2][0]
		for b: Array in o:
			seen[b[1]] += 1
			if not Boons.valid(b): distinct = false
	check(distinct, "every spin offers three different, valid boons")
	for r in 4: check(absf(seen[r] / 120.0 - float(DB.boons().chances[r])) < 2.0, "%s appears %.1f%% of the time" % [Boons.RARITIES[r], seen[r] / 120.0])
	for id: String in DB.boons().boons: check(not "{v}" in Boons.text([id, 3]) and Boons.value(id, 3) > 0.0, id + " has a legendary form and clear text")
	for bad: Variant in [null, [], ["nope", 1], ["damage", 9], ["defy", 0], ["damage", 1.0], [1, 1]]: check(not Boons.valid(bad), "bad boon refused")
	var plain := _hit_with([])
	check(_hit_with([["damage", 3]]).by_id(2).health < plain.by_id(2).health, "damage boon hurts more")
	check(_hit_with([["damage", 0], ["damage", 0]]).by_id(1).mod("damage") > 0.15, "boons stack")
	check(_hit_with([["burn", 3]]).by_id(2).health < plain.by_id(2).health - 10.0, "burning blades keep hurting")
	check(_hit_with([["leech", 3]], 50.0).by_id(1).health > 50.0, "blood drinker heals")
	check(_hit_with([["health", 3]]).by_id(1).max_health() > 170.0, "health boon raises the maximum")
	var quick := duel("tiro", 7.0).by_id(1)
	quick.attack = DB.attack("gladius_1")
	var slow := quick.windup()
	quick.take_boons([["haste", 3], ["cooldown", 3], ["start", 3]])
	check(quick.windup() < slow and quick.cooldown_of("shield_throw") < 4.0 and quick.ult == 100.0, "haste, cooldown and starting ultimate apply")
	var tough := duel()
	tough.by_id(1).take_boons([["defy", 3]])
	tough.by_id(1).health = 1.0
	for n in 300: tough.step(DT, {2: inp("tiro_slash" if n % 100 == 0 else "", false, PI)})
	check(types(tough).count("defied") == 1, "defy death works once per fight")
	var fire := duel()
	fire.by_id(1).take_boons([["burn", 3]])
	fire.by_id(2).health = 15.0
	for n in 200: fire.step(DT, {1: inp("light" if n == 0 else "")})
	check(not fire.by_id(2).alive() and "death" in types(fire), "fire can finish an enemy")
	var game: Script = load("res://scripts/game/main.gd")
	var again: CombatSim = game.make_sim(game.roster(2, ["A"], ["dual"], [[["speed", 1]]], 1))
	check(again.by_id(2).health > 1100.0 and again.by_id(2).power > 1.1 and again.by_id(1).mod("speed") > 0.0, "a second lap has tougher foes and keeps rewards")
	var s := Session.new()
	s.role = Session.Role.HOST
	s.players[2] = {"name": "P2", "online": true, "fighter": 2, "boons": [], "offers": [["damage", 0], ["armor", 1], ["defy", 3]]}
	s._host_receive(2, ["pick", 7])
	check(s.players[2].boons.is_empty() and s.choosing() == ["P2"], "a made-up choice is refused")
	s._host_receive(2, ["pick", 1])
	s._host_receive(2, ["pick", 2])
	check(s.players[2].boons == [["armor", 1]] and s.choosing().is_empty(), "each spin gives exactly one boon")
	s.free()


func _hit_with(list: Array, health := 0.0) -> CombatSim:
	var sim := duel()
	sim.by_id(1).take_boons(list)
	if health > 0.0: sim.by_id(1).health = health
	for n in 230: sim.step(DT, {1: inp("light" if n == 0 else "")})
	return sim


func test_limits() -> void:
	var sim := duel()
	var free := 0
	for n in 600:
		sim.by_id(1).health = 100.0
		if n % 6 == 0 and sim.by_id(1).state != Fighter.State.BROKEN: sim.by_id(1).stagger(0.4, sim, true)
		sim.step(DT, {})
		if sim.by_id(1).state == Fighter.State.MOVE: free += 1
	check(free > 200, "stagger spam still leaves time to act (%d/600)" % free)
	var tired := duel("tiro", 8.0)
	for n in 600: tired.step(DT, {1: inp("dodge")})
	check(tired.by_id(1).stamina < 60.0, "dodge spam drains stamina")
	check(tired.by_id(1).pos.length() <= CombatSim.ARENA_RADIUS, "arena wall holds")


func test_network_state() -> void:
	var a := duel()
	for n in 20: a.step(DT, {1: inp("light")})
	var b := duel()
	b.by_id(1).set_values(bytes_to_var(var_to_bytes(a.by_id(1).values(true))))
	check(b.by_id(1).values(true) == a.by_id(1).values(true), "snapshot round trip")
	var i := FighterInput.unpack(bytes_to_var(var_to_bytes(inp("a3", true, 1.5).pack())))
	check(i.want == "a3" and i.block and i.yaw == 1.5, "input round trip")


func test_ragdoll() -> void:
	for n in 20:
		var rig := Rig.new()
		root.add_child(rig)
		rig.build(DB.fighter("bull").look)
		rig.set_pose(Poses.stance("brute"), 10.0, 1.0, true, DT)
		rig.position = Vector3(0, 0, 11.0)
		rig.fall(Vector3(randf_range(-1, 1), 0.5, randf_range(-1, 1)).normalized() * 9.0)
		var sane := true
		for t in 240:
			rig.step_ragdoll(DT, Vector2(0, 11), 0.0)
			for p in rig.ragdoll.at: sane = sane and p.is_finite() and p.y > 0.0 and p.y < 4.0
		var fastest := 0.0
		for i in rig.ragdoll.at.size(): fastest = maxf(fastest, rig.ragdoll.at[i].distance_to(rig.ragdoll._old[i]) / Ragdoll.STEP)
		check(sane, "ragdoll stays in the arena")
		check(fastest < 0.8, "ragdoll settles (%.2f m/s)" % fastest)
		rig.free()


## A remote player reacts to what they see, `lag` seconds late. On-time reactions must still count.
func test_lag() -> void:
	for lag: float in [0.05, 0.15, 0.25]:
		for reaction: String in ["parry", "dodge", "none", "early"]:
			var sim := duel()
			var p := sim.by_id(1)
			p.remote = true
			var past: Array = []
			for n in 120:
				var e := sim.by_id(2)
				past.append([sim.time, e.windup() - e.state_time if e.state == Fighter.State.ATTACK else 9.0])
				var seen: Array = past[maxi(0, past.size() - 1 - roundi(lag / DT))]
				p.view_time = seen[0]
				var i := inp()
				if reaction == "parry": i.block = seen[1] < 0.08
				if reaction == "dodge" and seen[1] < 0.03: i.want = "dodge"
				if reaction == "early": i.block = seen[1] < 0.42 and seen[1] > 0.3
				sim.step(DT, {1: i, 2: inp("tiro_slash" if n == 0 else "", false, PI)})
			var label := "%s at %d ms lag" % [reaction, lag * 1000]
			var hits := types(sim).count("hit")
			if reaction == "parry": check("perfect_parry" in types(sim) and hits == 0, label)
			elif reaction == "dodge": check("perfect_dodge" in types(sim) and hits == 0, label)
			else: check(hits == 1, label + " is hit exactly once")
	var cheat := duel()
	cheat.by_id(1).remote = true   # never reports seeing anything
	for n in 120: cheat.step(DT, {2: inp("tiro_slash" if n == 0 else "", false, PI)})
	check("hit" in types(cheat), "withholding acknowledgements does not avoid damage")


func test_bad_input() -> void:
	check(Session.valid_input(inp("light", true, 1.0).pack()), "normal input accepted")
	for bad: Variant in [null, [], "x", [Vector2.ZERO], [Vector2(NAN, 0), 0.0, "", false, false, false],
			[Vector2.ZERO, INF, "", false, false, false], [Vector2.ZERO, 0.0, "bull_spin", false, false, false], [1, 2, 3, 4, 5, 6]]:
		check(not Session.valid_input(bad), "bad input refused: " + str(bad))
	check(Session.clean_name("  a[b] " + "x".repeat(50)).length() <= 14, "names are trimmed")


func test_coop() -> void:
	var game: Script = load("res://scripts/game/main.gd")
	print("co-op: fight, players, wins with 60% readers, avg s, avg survivors")
	for index in DB.fights().size():
		for count: int in [2, 4]:
			var wins := 0
			var total := 0.0
			var left := 0
			for s in 16:
				var names: Array = []
				for k in count: names.append("P%d" % k)
				var sim: CombatSim = game.make_sim(game.roster(index, names, count_styles(count)))
				var minds := {}
				for f in sim.fighters: minds[f.id] = PlayerBot.new(f, 0.6, s * 10 + f.id) if f.team == 1 else Brain.new(f, s)
				while sim.winner() == 0 and sim.time < 240.0:
					var inputs := {}
					for id: int in minds: inputs[id] = minds[id].think(DT, sim)
					sim.step(DT, inputs)
				check(sim.time < 240.0, "co-op fight ends")
				if sim.winner() == 1: wins += 1
				total += sim.time
				left += sim.fighters.filter(func(f: Fighter) -> bool: return f.team == 1 and f.alive()).size()
			print("%-12s %d  %2d/16  %5.1f  %.1f" % [DB.fights()[index].id, count, wins, total / 16.0, left / 16.0])
			check(wins >= 4, "%s is winnable with %d players" % [DB.fights()[index].id, count])


## Shield is kindest to beginners, dual swords kill fastest, trident is slowest but controls the fight.
func test_identity() -> void:
	var easy := {}
	var speed := {}
	var control := {}
	print("weapon   beginner wins: First Blood, pair, Bull /30   expert s vs Bull   enemy helpless")
	for style: String in DB.STYLES:
		var wins := [0, 0, 0]
		var time := 0.0
		var helpless := 0.0
		for f in 4:
			var novice := f < 3
			for s in 30:
				var sim := CombatSim.new()
				var bot := PlayerBot.new(sim.add(style, 1, Vector2(0, 5)), 0.5 if novice else 0.95, s)
				bot.novice = novice
				var brains := {}
				var foes: Array = DB.fights()[mini(f, 2)].enemies
				for k in foes.size():
					var e := sim.add(foes[k], 2, Vector2(k * 3.0 - (foes.size() - 1) * 1.5, -4), PI)
					brains[e.id] = Brain.new(e, s)
				while sim.winner() == 0 and sim.time < 240.0:
					var inputs := {1: bot.think(DT, sim)}
					for id: int in brains: inputs[id] = brains[id].think(DT, sim)
					sim.step(DT, inputs)
					if not novice and sim.by_id(2).state in [Fighter.State.SNARED, Fighter.State.DOWN, Fighter.State.STAGGER, Fighter.State.BROKEN]: helpless += DT
				if novice and sim.winner() == 1: wins[f] += 1
				if not novice: time += sim.time
		easy[style] = wins[0] + wins[1] + wins[2]
		speed[style] = time / 30.0
		control[style] = helpless / time
		print("%-8s %2d/30  %2d/30  %2d/30   %5.1f   %3d%%" % [style, wins[0], wins[1], wins[2], time / 30.0, control[style] * 100.0])
	check(easy.player > easy.dual and easy.player > easy.net, "shield is the easiest start")
	check(speed.dual < speed.player and speed.dual < speed.net, "dual swords kill fastest")
	check(control.net > control.dual, "trident controls more than dual swords")


func count_styles(n: int) -> Array:
	return range(n).map(func(k: int) -> String: return DB.STYLES[k % 3])


func test_balance(only: String, style: String) -> void:
	print("style: ", style)
	print("fight         skill  wins  avg s  avg hp left")
	var rate := {}
	for fight: Dictionary in DB.fights():
		if only != "" and fight.id != only: continue
		for skill: float in [0.0, 0.6, 0.95]:
			var wins := 0
			var total := 0.0
			var hp := 0.0
			for s in 30:
				var sim := CombatSim.new()
				var p := sim.add(style, 1, Vector2(0, 5))
				var brains := {}
				for k in fight.enemies.size():
					var e := sim.add(fight.enemies[k], 2, Vector2(k * 3.0 - (fight.enemies.size() - 1) * 1.5, -4), PI)
					brains[e.id] = Brain.new(e, s)
				var bot := PlayerBot.new(p, skill, s)
				while sim.winner() == 0 and sim.time < 300.0:
					var inputs := {1: bot.think(DT, sim)}
					for id: int in brains: inputs[id] = brains[id].think(DT, sim)
					sim.step(DT, inputs)
				check(sim.time < 300.0, "%s ends (skill %s seed %d)" % [fight.id, skill, s])
				if sim.winner() == 1:
					wins += 1
					hp += p.health
				total += sim.time
			rate[[fight.id, skill]] = wins
			print("%-13s %.2f   %2d/30  %5.1f  %5.1f" % [fight.id, skill, wins, total / 30.0, hp / maxf(1, wins)])
		check(rate[[fight.id, 0.95]] >= rate[[fight.id, 0.0]], fight.id + " rewards reading attacks")
	if not rate.has(["bull", 0.0]): return
	check(rate[["bull", 0.0]] <= 6, "mashing does not beat the Bull")
	check(rate[["bull", 0.95]] >= 18, "skilled play beats the Bull")
