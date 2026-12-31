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


func duel(enemy := "tiro", gap := 1.5) -> CombatSim:
	var sim := CombatSim.new()
	sim.add("player", 1, Vector2(0, gap), 0.0)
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
	var only := ""   # --only=rules or --only=<fight id>, so parts can run side by side
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="): only = arg.get_slice("=", 1)
	if only in ["", "rules"]:
		test_data()
		test_patterns()
		test_defence()
		test_offence()
		test_limits()
		test_network_state()
		test_ragdoll()
		test_lag()
		test_bad_input()
	if only in ["", "coop"]: test_coop()
	if not only in ["rules", "coop"]: test_balance(only)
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
	check(exchange("tiro_slash", idle).by_id(1).health < 100.0, "standing still gets hit")
	var parry := exchange("tiro_slash", func(l: float) -> FighterInput: return inp("", l < 0.08))
	check("perfect_parry" in types(parry), "late block is a perfect parry")
	check(parry.by_id(1).health == 100.0 and parry.by_id(2).posture > 0.0, "parry protects and hurts posture")
	var held := exchange("tiro_slash", func(_l: float) -> FighterInput: return inp("", true))
	check("block" in types(held) and held.by_id(1).health == 100.0, "held block absorbs a normal attack")
	var red := exchange("bull_spin", func(_l: float) -> FighterInput: return inp("", true))
	check(red.by_id(1).health < 100.0, "red attacks ignore block")
	var dodge := exchange("tiro_slash", func(l: float) -> FighterInput: return inp("dodge" if l < 0.03 and l > 0.0 else ""))
	check("perfect_dodge" in types(dodge) and dodge.by_id(1).health == 100.0, "late dodge is a perfect dodge")
	var away := exchange("tiro_slash", func(_l: float) -> FighterInput: return inp("", true, PI))
	check(away.by_id(1).health < 100.0, "block does not cover the back")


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
	for n in 40: feint.step(DT, {1: inp("light" if n == 0 else "", n in [4, 5, 6])})
	check(feint.by_id(2).health == DB.fighter("tiro").health, "early windup cancels into block")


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
	b.by_id(1).apply_snapshot(bytes_to_var(var_to_bytes(a.by_id(1).snapshot())))
	check(b.by_id(1).snapshot() == a.by_id(1).snapshot(), "snapshot round trip")
	var i := FighterInput.unpack(bytes_to_var(var_to_bytes(inp("kick", true, 1.5).pack())))
	check(i.want == "kick" and i.block and i.yaw == 1.5, "input round trip")


func test_ragdoll() -> void:
	for n in 20:
		var rig := Rig.new()
		root.add_child(rig)
		rig.build(DB.fighter("bull").look)
		rig.set_pose(Poses.GUARD, 10.0, 1.0, true, DT)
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
				var sim: CombatSim = game.make_sim(game.roster(index, names))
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


func test_balance(only: String) -> void:
	print("fight         skill  wins  avg s  avg hp left")
	var rate := {}
	for fight: Dictionary in DB.fights():
		if only != "" and fight.id != only: continue
		for skill: float in [0.0, 0.6, 0.95]:
			var wins := 0
			var total := 0.0
			var hp := 0.0
			for s in 40:
				var sim := CombatSim.new()
				var p := sim.add("player", 1, Vector2(0, 5))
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
			print("%-13s %.2f   %2d/40  %5.1f  %5.1f" % [fight.id, skill, wins, total / 40.0, hp / maxf(1, wins)])
		check(rate[[fight.id, 0.95]] >= rate[[fight.id, 0.0]], fight.id + " rewards reading attacks")
	if not rate.has(["bull", 0.0]): return
	check(rate[["bull", 0.0]] <= 10, "mashing does not beat the Bull")
	check(rate[["bull", 0.95]] >= 20, "skilled play beats the Bull")
