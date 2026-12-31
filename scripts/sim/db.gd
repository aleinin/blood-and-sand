class_name DB
extends RefCounted
## Loads game content from data/*.json. Add content there, not in combat code.

const STYLES := ["player", "dual", "net"]   ## playable weapon styles, by fighter id
const ATTACK_DEFAULTS := {
	"anims": ["slash_rl"], "limb": "r", "windup": 0.5, "active": 0.1, "recovery": 0.5, "damage": 10.0, "posture": 10.0,
	"stamina": 10.0, "step": 0.0, "dash": false, "track": 4.0, "next": "", "auto": "", "intent": "white",
	"chargeable": false, "cancel": false, "heavy": false, "armor": false, "guard_break": false, "knockdown": false,
	"evade": false, "ult": false, "cooldown": 0.0, "area": 0.0, "projectile": 0.0, "snare": 0.0, "pull": 0.0, "knock": 0.0, "stagger": 0.0,
	"carry": false, "leap": false, "sure": false, "drift": 0.0, "bounces": 0, "flight": 1.0, "on_hit": "", "splash": 0.0,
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


static var _boons: Dictionary = {}

static func boons() -> Dictionary:
	if _boons.is_empty(): _boons = _load("res://data/boons.json")
	return _boons
