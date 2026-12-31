extends SceneTree
## Sends real key and mouse events through the full game scene.

var failed := 0
var game: Node


func check(ok: bool, label: String) -> void:
	print(("ok    " if ok else "FAIL  ") + label)
	if not ok: failed += 1


func key(code: int, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code as Key
	e.keycode = code as Key
	e.pressed = down
	Input.parse_input_event(e)


func mouse(button: int, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button as MouseButton
	e.pressed = down
	e.position = Vector2(800, 200)
	Input.parse_input_event(e)


func ticks(n: int) -> void:
	for i in n: await physics_frame


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await ticks(3)
	check(game.menu.visible and not game.running, "starts on the menu")
	game.session.my_style = "player"
	game.menu.fight_chosen.emit(0)
	game.brains.clear()   # enemy stands still
	await ticks(3)
	var me: Fighter = game.me
	var y := me.pos.y
	key(KEY_W, true)
	await ticks(20)
	key(KEY_W, false)
	check(me.pos.y < y - 0.5, "W moves up the screen")
	await ticks(10)
	mouse(MOUSE_BUTTON_LEFT, true)
	await ticks(3)
	mouse(MOUSE_BUTTON_LEFT, false)
	await ticks(2)
	check(me.attack_id == "gladius_1", "click is a light attack")
	await ticks(60)
	mouse(MOUSE_BUTTON_LEFT, true)
	await ticks(75)
	check(me.state == Fighter.State.CHARGE, "holding charges")
	mouse(MOUSE_BUTTON_LEFT, false)
	await ticks(3)
	check(me.attack_id == "gladius_charged", "release swings the charged attack")
	await ticks(70)
	mouse(MOUSE_BUTTON_RIGHT, true)
	await ticks(3)
	check(me.state == Fighter.State.BLOCK, "right click blocks")
	mouse(MOUSE_BUTTON_RIGHT, false)
	await ticks(60)
	for row: Array in [[KEY_Q, "shield_throw"], [KEY_F, "spartan_kick"], [KEY_E, "leap_slam"], [KEY_R, "ult_sword"]]:
		me.ult = 100.0
		me.stamina = 100.0
		key(row[0], true)
		await ticks(3)
		key(row[0], false)
		check(me.attack_id == row[1], row[1] + " key works")
		await ticks(120 if row[0] != KEY_R else 260)
	key(KEY_SPACE, true)
	await ticks(3)
	key(KEY_SPACE, false)
	check(me.state == Fighter.State.DODGE, "space dodges")
	await ticks(40)
	mouse(MOUSE_BUTTON_MIDDLE, true)
	mouse(MOUSE_BUTTON_MIDDLE, false)
	await ticks(3)
	check(game.local.locked != null, "middle click locks on")
	key(KEY_ESCAPE, true)
	key(KEY_ESCAPE, false)
	await ticks(3)
	check(game.menu.paused and not game.running, "escape pauses")
	key(KEY_ESCAPE, true)
	key(KEY_ESCAPE, false)
	await ticks(3)
	check(game.running, "escape resumes")
	game.slowmo.trigger(0.2, 0.2, 0.2, true)
	game.slowmo.update(0.01)
	check(Engine.time_scale < 0.3, "slow motion slows play")
	for i in 60: game.slowmo.update(0.02)
	check(Engine.time_scale == 1.0, "slow motion always returns to full speed")
	game.sim.by_id(2)._enter(Fighter.State.DEAD)
	await ticks(170)
	check(game.menu.machine != null and not game.running, "winning opens the slot machine")
	key(KEY_SPACE, true)
	key(KEY_SPACE, false)
	await ticks(230)
	check(game.menu.machine.ready_to_pick(), "space pulls the lever and the reels stop")
	key(KEY_2, true)
	key(KEY_2, false)
	await ticks(4)
	check(game.menu.machine == null and game.run_boons.size() == 1, "pressing 2 keeps one reward and shows the result")
	game.menu.run_continued.emit(1)
	await ticks(3)
	check(game.me.boons.size() == 1, "the reward carries into the next fight")
	game._stop_fight()
	game.menu.fight_chosen.emit(0)
	await ticks(3)
	check(game.me.boons.is_empty(), "a new run starts clean")
	game._leave()
	game.menu.settings.intent = false
	game.menu.tutorial_pressed.emit()
	await ticks(3)
	check(game.tutorial != null and game.menu.visible and not game.running, "the tutorial opens on a card")
	key(KEY_ENTER, true)
	key(KEY_ENTER, false)
	await ticks(3)
	check(game.running and not game.menu.visible and game.hud.show_intent, "enter starts the lesson, with signs shown even if turned off")
	key(KEY_T, true)
	key(KEY_T, false)
	await ticks(3)
	check(game.tutorial.at == 1 and game.menu.visible, "T skips to the next card")
	game._resume()
	await ticks(3)
	key(KEY_ESCAPE, true)
	key(KEY_ESCAPE, false)
	await ticks(3)
	check(game.menu.paused, "escape pauses the tutorial")
	game.menu.guide(0, game.menu.pause)
	key(KEY_ESCAPE, true)
	key(KEY_ESCAPE, false)
	await ticks(3)
	check(game.menu.paused, "escape leaves the guide for the pause menu")
	game._resume()
	for n in 12: if game.tutorial: game._next_lesson(game.tutorial.at + 1)
	await ticks(3)
	check(game.tutorial == null and game.menu.visible and not game.hud.show_intent, "the tutorial ends and restores the setting")
	game.menu.fight_chosen.emit(0)
	await ticks(3)
	check(game.running and game.tutorial == null and game.brains.size() == 1, "a real fight starts after the tutorial")
	print("input tests: %d failed" % failed)
	quit(1 if failed else 0)
