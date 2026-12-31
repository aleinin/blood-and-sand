class_name DB
extends RefCounted
## Loads game content from data/*.json. Add content there, not in combat code.

const ATTACK_DEFAULTS := {
	"anim": "slash_rl", "windup": 0.5, "active": 0.1, "recovery": 0.5, "damage": 10.0, "posture": 10.0,
	"stamina": 10.0, "reach": 1.8, "from": 0.0, "to": 0.0, "width": 3.0, "lunge": 0.0, "track": 4.0,
	"next": "", "intent": "white", "chargeable": false, "cancel": false, "heavy": false, "armor": false,
	"guard_break": false, "knockdown": false, "all_arc": false, "cooldown": 0.0,
}

static var _attacks: Dictionary = {}
static var _fighters: Dictionary = {}
static var _fights: Array = []


static func attack(id: String) -> Dictionary:
	if _attacks.is_empty():
		_attacks = _load("res://data/attacks.json")
		for key: String in _attacks:
			_attacks[key].merge(ATTACK_DEFAULTS)
	return _attacks.get(id, {})


static func attack_ids() -> Array:
	attack("")
	return _attacks.keys()


static func fighter(id: String) -> Dictionary:
	if _fighters.is_empty():
		_fighters = _load("res://data/fighters.json")
	return _fighters[id]


static func fights() -> Array:
	if _fights.is_empty():
		_fights = _load("res://data/fights.json")
	return _fights


static func _load(path: String) -> Variant:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	assert(parsed != null, "Bad JSON in " + path)
	return parsed
