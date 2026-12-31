class_name Blade
extends RefCounted
## Where a weapon physically is during a swing, from the same poses the animation shows.
## The forearm counts too, so point-blank swings do not pass through people.
## Results are flat segments (x right, y backward) relative to the fighter, cached per body and move.

const SAMPLES := 48
const LAG := 1.0 / 60.0   ## hits are tested just before the body moves each tick, which matters for fast dashes
## Hand-to-tip length, used by the drawn weapon as well.
const TIP := {"gladius": 0.84, "spatha": 1.18, "greatsword": 1.0, "dual": 0.94, "trident": 1.30}

static var _cache: Dictionary = {}


static func bake(look: Dictionary, attack: Dictionary, anim: String) -> Array:
	var key := [look.height, look.bulk, look.weapon, look.stance, anim, attack.limb]
	if not _cache.has(key):
		var out: Array = []
		for i in SAMPLES + 1: out.append(_segments(look, attack.limb, anim, float(i) / SAMPLES))
		_cache[key] = out
	return _cache[key]


## Furthest a body straight ahead can stand and still be hit by every version of the move.
static func reach(look: Dictionary, attack: Dictionary) -> float:
	if attack.area > 0.0: return attack.area
	var key := ["reach", look.height, look.bulk, look.weapon, look.stance, attack.anims, attack.limb]
	if _cache.has(key): return _cache[key]
	var worst := 9.0
	for anim: String in attack.anims:
		var best := 0.0
		for sample: Array in bake(look, attack, anim):
			for s: Array in sample:
				for d in range(28, 0, -1):
					var at := Vector2(0, -d * 0.1)
					if d * 0.1 <= best: break
					if Geometry2D.get_closest_point_to_segment(at, s[0], s[1]).distance_to(at) <= 0.27: best = d * 0.1
		worst = minf(worst, best)
	_cache[key] = worst
	return worst


static func body_radius(look: Dictionary) -> float:
	return 0.27 * float(look.bulk) * float(look.height)


## The weapon as [base, tip] lines in the fighter's own space, before scaling by height. Trails draw exactly these.
static func lines(look: Dictionary, limb: String, anim: String, p: float) -> Array:
	var pose := Poses.swing(anim, p, look.stance)
	var turn := Basis(Vector3.UP, TAU * p if anim in Poses.SPINS else 0.0)
	var pelvis := Transform3D(turn, Vector3.ZERO) * _joint(pose, "pelvis", Vector3(0, 0.95 - float(pose.get("drop", 0.0)), 0))
	if limb == "foot":
		var knee := pelvis * _joint(pose, "th_r", Vector3(0.105 * look.bulk, -0.06, 0)) * _joint(pose, "kn_r", Vector3(0, -0.43, 0))
		return [[knee.origin, knee * Vector3(0, -0.42, -0.1)]]
	var spine := pelvis * _joint(pose, "spine", Vector3(0, 0.12, 0))
	if limb == "shield":
		var arm := spine * _joint(pose, "sh_l", Vector3(-0.255 * look.bulk, 0.41, 0)) * _joint(pose, "el_l", Vector3(0, -0.3, 0))
		var face := turn * Basis(Vector3.UP, deg_to_rad((pose.get("shield", Vector3.ZERO) as Vector3).y))
		var middle := arm * Vector3(0, -0.2, 0) + face * Vector3(0, 0, -0.12)
		return [[middle - face.x * 0.3, middle + face.x * 0.3]]
	var out: Array = []
	for side: String in (["r", "l"] if limb == "both" else [limb]):
		var s := 1.0 if side == "r" else -1.0
		var elbow := spine * _joint(pose, "sh_" + side, Vector3(s * 0.255 * look.bulk, 0.41, 0)) * _joint(pose, "el_" + side, Vector3(0, -0.3, 0))
		var hand := elbow * _joint(pose, "wr_" + side, Vector3(0, -0.29, 0))
		out.append([elbow.origin, hand * Vector3(0, 0, -float(TIP[look.weapon]))])
	return out


static func _segments(look: Dictionary, limb: String, anim: String, p: float) -> Array:
	var size: float = look.height
	if limb == "body": return [[Vector2(-0.34, -0.5) * size, Vector2(0.34, -0.5) * size]]
	var out: Array = []
	for l: Array in lines(look, limb, anim, p):
		var flat := _flat(l[0], l[1], size)
		if not flat.is_empty(): out.append(flat)
	return out


static func _joint(pose: Dictionary, id: String, at: Vector3) -> Transform3D:
	return Transform3D(Basis.from_euler((pose.get(id, Vector3.ZERO) as Vector3) * PI / 180.0), at)


## Drop to the ground plane, ignoring any part that passes over everyone's head.
static func _flat(a: Vector3, b: Vector3, size: float) -> Array:
	const TOP := 1.75
	if a.y > TOP and b.y > TOP: return []
	if a.y > TOP: a = b.lerp(a, (TOP - b.y) / (a.y - b.y))
	elif b.y > TOP: b = a.lerp(b, (TOP - a.y) / (b.y - a.y))
	return [Vector2(a.x, a.z) * size, Vector2(b.x, b.z) * size]


## How far a move has carried the body at a moment of its swing. Must mirror Fighter._step_forward.
static func advance(a: Dictionary, windup: float, t: float) -> float:
	if a.leap: return float(a.step) * clampf((t - windup * 0.15) / (windup * 0.85), 0.0, 1.0)
	if a.dash: return float(a.step) * clampf((t - windup) / float(a.active), 0.0, 1.0)
	var span: float = windup * 0.4 + float(a.active)
	return float(a.step) * (1.0 - cos(PI * clampf((t - windup * 0.6) / span, 0.0, 1.0))) * 0.5


## The ground a move covers, as {lines: [[a, b]], radius}, relative to where it starts (x right, y back).
## Any enemy whose centre is inside gets hit if they stay there. Used for the marks on the sand.
static func zone(f: Fighter, move: String, anim: String, target_radius: float) -> Dictionary:
	var a := DB.attack(move)
	var edge := (CombatSim.HERO_EDGE if f.def.has("abilities") else CombatSim.EDGE) + target_radius
	var w: float = float(a.windup) * f.speed_scale / (1.0 + f.haste())
	if a.projectile > 0.0: return {"lines": [[Vector2(0, -0.6), Vector2(0, -0.6 - float(a.projectile))]], "radius": CombatSim.NET_SIZE + target_radius}
	var out: Array = []
	if a.area > 0.0:
		out.append([Vector2(0, -advance(a, w, w)), Vector2(0, -advance(a, w, w + float(a.active) - LAG))])
		return {"lines": out, "radius": float(a.area) + edge}
	var path := bake(f.def.look, a, anim)
	var lag := LAG if a.dash else 0.0
	const STEPS := 30
	var last: Array = []
	for i in STEPS + 1:
		var p := float(i) / STEPS
		var ahead := Vector2(0, -advance(a, w, w + p * float(a.active) - lag))
		var now: Array = path[roundi(p * SAMPLES)]
		for k in now.size():
			out.append([now[k][0] + ahead, now[k][1] + ahead])
			if last.size() == now.size(): out.append([last[k][1], now[k][1] + ahead])   # joins the tips, for a smooth edge
		last = now.map(func(s: Array) -> Array: return [s[0] + ahead, s[1] + ahead])
	return {"lines": out, "radius": edge}


## at is relative to the fighter, turned into its own frame.
static func in_zone(z: Dictionary, at: Vector2) -> bool:
	for s: Array in z.lines:
		if Geometry2D.get_closest_point_to_segment(at, s[0], s[1]).distance_to(at) <= z.radius: return true
	return false


## Farthest point straight ahead that every version of a move covers.
static func range_ahead(f: Fighter, move: String) -> float:
	var key := ["range", f.kind, move]
	if not _cache.has(key):
		var worst := 99.0
		for anim: String in DB.attack(move).anims:
			var z := zone(f, move, anim, 0.25)
			var d := 0.0
			for s: Array in z.lines: d = maxf(d, maxf(-s[0].y, -s[1].y) + z.radius)
			while d > 0.3 and not in_zone(z, Vector2(0, -d)): d -= 0.05
			worst = minf(worst, d)
		_cache[key] = worst
	return _cache[key]
