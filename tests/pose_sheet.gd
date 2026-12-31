extends SceneTree
## Renders dodges and a knockdown in stages. godot --path . --script res://tests/pose_sheet.gd -- <folder>


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out: String = OS.get_cmdline_user_args()[0]
	var game: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await process_frame
	var shots := {"roll": Vector2(0, -1), "back": Vector2(0, 1), "side": Vector2(1, 0), "fall": Vector2.ZERO}
	for kind: String in shots:
		game.start(0)
		game.brains.clear()
		game.running = false
		game.set_process(false)
		game.camera.fov = 24.0
		var me: Fighter = game.me
		me.pos = Vector2.ZERO
		me.prev_pos = Vector2.ZERO
		game.sim.by_id(2).pos = Vector2(0, -9)
		var input := FighterInput.new()
		input.move = shots[kind]
		if kind != "fall": input.want = "dodge"
		else:
			me.vel = Vector2(0, 6)
			me.stun = 1.0
			game.views[me.id].punch(Vector2(0, 1), 2.0)
			me._enter(Fighter.State.DOWN)
		var tick := 0
		var marks := [3, 9, 15, 21, 27] if kind != "fall" else [6, 16, 30, 48, 62]
		while tick <= marks[-1]:
			await physics_frame
			game.sim.step(1.0 / 60.0, {1: input})
			input.want = ""
			tick += 1
			var at := Vector3(me.pos.x, 0.8, me.pos.y)
			game.camera.position = at + Vector3(6.5, 2.6, 2.5)
			game.camera.look_at(at)
			if tick in marks:
				await process_frame
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png("%s/%s_%02d.png" % [out, kind, tick])
	quit()
