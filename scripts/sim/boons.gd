class_name Boons
extends RefCounted
## Slot machine effects. A boon in play is [id, rarity], rarity being an index into RARITIES.

const RARITIES := ["Common", "Rare", "Epic", "Legendary"]
const COLORS := [Color("b9ad98"), Color("4d9be6"), Color("b061f0"), Color("ffa51f")]


static func roll(rng: RandomNumberGenerator, count := 3) -> Array:
	var all := DB.boons()
	var out: Array = []
	while out.size() < count:
		var at := rng.randf() * 100.0
		var rarity := 0
		while rarity < 3 and at >= float(all.chances[rarity]):
			at -= float(all.chances[rarity])
			rarity += 1
		var ids: Array = all.boons.keys().filter(func(id: String) -> bool:
			return value(id, rarity) > 0.0 and not out.any(func(o: Array) -> bool: return o[0] == id))
		out.append([ids[rng.randi() % ids.size()], rarity])
	return out


static func value(id: String, rarity: int) -> float:
	return float(DB.boons().boons[id].values[rarity])


static func title(b: Array) -> String:
	return DB.boons().boons[b[0]].name


static func text(b: Array) -> String:
	var d: Dictionary = DB.boons().boons[b[0]]
	return String(d.text).replace("{v}", _amount(d, value(b[0], b[1])))


static func _amount(d: Dictionary, v: float) -> String:
	return str(roundi(v * 100.0)) + "%" if d.get("percent", true) else str(snappedf(v, 0.1)).trim_suffix(".0")


## The same line with the whole span of values, from the weakest find to the best.
static func span(id: String) -> String:
	var d: Dictionary = DB.boons().boons[id]
	var real: Array = d.values.filter(func(v: float) -> bool: return v > 0.0)
	var low := _amount(d, real[0])
	return String(d.text).replace("{v}", low if real.size() == 1 else low.trim_suffix("%") + " to " + _amount(d, real[-1]))


static func help(id: String) -> String: return DB.boons().boons[id].help


## True for something that really is a boon; used on data from other computers.
static func valid(b: Variant) -> bool:
	return b is Array and b.size() == 2 and b[0] is String and b[1] is int and b[1] >= 0 and b[1] < 4 \
		and DB.boons().boons.has(b[0]) and value(b[0], b[1]) > 0.0


static func best(offers: Array) -> Array:
	var out: Array = offers[0]
	for o: Array in offers:
		if o[1] > out[1]: out = o
	return out
