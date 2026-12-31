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
	var only := ""   # --only=rules or --only=<fight id>, so parts can run side by side
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--only="): only = arg.get_slice("=", 1)
	if only in ["", "rules"]:
		test_data()
		test_defence()
		test_offence()
		test_limits()
		test_network_state()
	if only != "rules": test_balance(only)
	print("%d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)


func test_data() -> void:
	for id: String in DB.attack_ids():
		var a := DB.attack(id)
		check(a.next == "" or not DB.attack(a.next).is_empty(), id + " next exists")
		if id.begins_with("tiro") or id.begins_with("bull"):
			check(a.windup >= 0.45, id + " gives at least 450 ms of warning")
	for fight: Dictionary in DB.fights():
		for kind: String in fight.enemies:
			for p: Dictionary in DB.fighter(kind).ai.patterns:
				for a: String in p.attacks: check(not DB.attack(a).is_empty(), a + " exists")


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
	check(sim.by_id(2).health < 190.0, "light attack connects in reach")
	check(sim.by_id(1).attack_serial >= 2, "light attacks chain")
	var far := duel("tiro", 6.0)
	for n in 40: far.step(DT, {1: inp("light")})
	check(far.by_id(2).health == 190.0, "attack misses out of reach")
	var behind := duel()
	behind.by_id(1).yaw = PI
	for n in 30: behind.step(DT, {1: inp("light", false, PI)})
	check(behind.by_id(2).health == 190.0, "attack misses when facing away")
	var charge := duel()
	for n in 80:
		var i := inp("light" if n == 0 else "")
		i.hold = n < 65
		charge.step(DT, {1: i})
	check(charge.by_id(1).attack_id == "gladius_charged" and charge.by_id(2).health <= 146.0, "held attack charges")
	var feint := duel()
	for n in 40: feint.step(DT, {1: inp("light" if n == 0 else "", n in [4, 5, 6])})
	check(feint.by_id(2).health == 190.0, "early windup cancels into block")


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
