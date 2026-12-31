extends SceneTree
## Renders stances, guards and stages of a few swings, then the impale. godot --path . --script res://tests/swing_sheet.gd -- <folder>

const ROWS := {"player": ["gladius_1", 0], "dual": ["dual_4", 0], "net": ["trident_1", 0], "bull": ["bull_swing_2", 1]}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var game: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	for kind: String in ROWS:
		game._build([{"kind": kind, "team": 1, "pos": Vector2.ZERO, "yaw": 0.0, "name": "", "cloth": "", "health": 1.0},
			{"kind": "tiro", "team": 2, "pos": Vector2(0, -9), "yaw": 0.0, "name": "", "cloth": "", "health": 1.0}], 1)
		game.menu.hide()
		game.hud.hide()
		game.hud.set_process(false)
		game.running = false
		game.set_process(false)
		game.camera.fov = 24.0
		var me: Fighter = game.me
		var move: String = ROWS[kind][0]
		var a := DB.attack(move)
		var marks := {30: 0, 34 + int(a.windup * 57): 1, 36 + int((a.windup + a.active * 0.5) * 60): 2, 36 + int((a.windup + a.active) * 60): 3, 150: 4}
		var input := FighterInput.new()
		for tick in 152:
			if tick == 34:
				me.attack_serial = ROWS[kind][1]
				me._start_attack(move, game.sim)
			input.block = tick > 110
			await physics_frame
			game.sim.step(1.0 / 60.0, {1: input})
			var at := Vector3(me.pos.x, 0.9, me.pos.y)
			game.camera.position = at + Vector3(4.5, 2.6, -5.0)
			game.camera.look_at(at)
			if tick in marks:
				await process_frame
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("%s/%s_%d.png" % [out, kind, marks[tick]])
	for foe: String in ["tiro", "bull"]:
		game._build([{"kind": "net", "team": 1, "pos": Vector2(0, 1.0), "yaw": 0.0, "name": "", "cloth": "", "health": 1.0},
			{"kind": foe, "team": 2, "pos": Vector2(0, -1.0), "yaw": PI, "name": "", "cloth": "", "health": 1.0}], 1)
		game._stop_fight()
		var hands := FighterInput.new()
		for tick in 100:
			hands.want = "a2" if tick == 24 else ""
			await physics_frame
			game.sim.step(1.0 / 60.0, {1: hands})
			for e: Dictionary in game.sim.take_events(): game._show(e)
			game.camera.position = Vector3(8.5, 3.0, 0.4)
			game.camera.look_at(Vector3(0, 1.1, -0.4))
			if tick in [36, 46, 60, 74, 90]:
				await process_frame
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("%s/impale_%s_%d.png" % [out, foe, [36, 46, 60, 74, 90].find(tick)])
	quit()
