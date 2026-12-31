class_name LocalInput
extends RefCounted
## Turns keyboard and mouse into FighterInput. Actions live in InputMap, ready for remapping.

const KEYS := {
	"move_up": KEY_W, "move_down": KEY_S, "move_left": KEY_A, "move_right": KEY_D, "sprint": KEY_SHIFT,
	"dodge": KEY_SPACE, "secondary": KEY_Q, "special": KEY_E, "kick": KEY_F,
}
const BUTTONS := {"attack": MOUSE_BUTTON_LEFT, "block": MOUSE_BUTTON_RIGHT, "lock": MOUSE_BUTTON_MIDDLE}
const ACTIONS := ["dodge", "secondary", "special", "kick"]

var locked: Fighter
var _want := ""


func _init() -> void:
	for a: String in KEYS: _bind(a, KEYS[a], false)
	for a: String in BUTTONS: _bind(a, BUTTONS[a], true)


func _bind(action: String, code: int, mouse: bool) -> void:
	if InputMap.has_action(action): return
	InputMap.add_action(action)
	var e: InputEvent
	if mouse:
		e = InputEventMouseButton.new()
		(e as InputEventMouseButton).button_index = code as MouseButton
	else:
		e = InputEventKey.new()
		(e as InputEventKey).physical_keycode = code as Key
	InputMap.action_add_event(action, e)


func handle(event: InputEvent, me: Fighter, sim: CombatSim) -> void:
	if event.is_action_pressed("attack"): _want = "light"
	for a: String in ACTIONS:
		if event.is_action_pressed(a): _want = a
	if event.is_action_pressed("lock"): locked = null if locked else sim.nearest_enemy(me)
	if event is InputEventMouseButton and event.pressed and locked:
		var wheel: int = (event as InputEventMouseButton).button_index
		if wheel == MOUSE_BUTTON_WHEEL_UP or wheel == MOUSE_BUTTON_WHEEL_DOWN:
			var foes := sim.enemies_of(me)
			if not foes.is_empty():
				var step := 1 if wheel == MOUSE_BUTTON_WHEEL_UP else -1
				locked = foes[posmod(foes.find(locked) + step, foes.size())]


func read(me: Fighter, sim: CombatSim, camera: Camera3D) -> FighterInput:
	var i := FighterInput.new()
	i.move = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	i.block = Input.is_action_pressed("block")
	i.hold = Input.is_action_pressed("attack")
	i.sprint = Input.is_action_pressed("sprint")
	i.want = _want
	_want = ""
	if locked and not locked.alive(): locked = sim.nearest_enemy(me)
	var aim := me.pos + me.forward()
	if locked: aim = locked.pos
	else:
		var mouse := camera.get_viewport().get_mouse_position()
		var hit: Variant = Plane(Vector3.UP, 0.9).intersects_ray(camera.project_ray_origin(mouse), camera.project_ray_normal(mouse))
		if hit != null: aim = Vector2(hit.x, hit.z)
	var d := aim - me.pos
	i.yaw = atan2(-d.x, -d.y) if d.length() > 0.15 else me.yaw
	return i
