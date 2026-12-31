class_name Blade
extends RefCounted
## Where a weapon physically is during a swing, from the same poses the animation shows.
## The forearm counts too, so point-blank swings do not pass through people.
## Results are flat segments (x right, y backward) relative to the fighter, cached per body and move.

const SAMPLES := 48
## Hand-to-tip length, used by the drawn weapon as well.
const TIP := {"gladius": 0.84, "greatsword": 1.0, "dual": 0.80, "trident": 1.30}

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
