class_name Ragdoll
extends RefCounted
## Small point-and-stick body physics for falls. Display only: the simulation never sees it.

enum { PELVIS, CHEST, HEAD, EL_R, HAND_R, EL_L, HAND_L, KN_R, FT_R, KN_L, FT_L, SH_R, SH_L, HIP_R, HIP_L }

const STICKS := [
	[PELVIS, CHEST], [SH_R, SH_L], [CHEST, SH_R], [CHEST, SH_L], [PELVIS, SH_R], [PELVIS, SH_L],
	[HIP_R, HIP_L], [PELVIS, HIP_R], [PELVIS, HIP_L], [CHEST, HIP_R], [CHEST, HIP_L], [SH_R, HIP_L], [SH_L, HIP_R], [SH_R, HIP_R], [SH_L, HIP_L],
	[CHEST, HEAD], [HEAD, SH_R], [HEAD, SH_L], [SH_R, EL_R], [EL_R, HAND_R], [SH_L, EL_L], [EL_L, HAND_L],
	[HIP_R, KN_R], [KN_R, FT_R], [HIP_L, KN_L], [KN_L, FT_L],
]
## Pairs that may not fold closer than this.
const SPREAD := [[HAND_R, SH_R, 0.28], [HAND_L, SH_L, 0.28], [FT_R, HIP_R, 0.5], [FT_L, HIP_L, 0.5], [KN_R, KN_L, 0.16], [FT_R, FT_L, 0.16], [HAND_R, PELVIS, 0.24], [HAND_L, PELVIS, 0.24]]
const STEP := 1.0 / 90.0

var at: Array[Vector3] = []
var _old: Array[Vector3] = []
var _length: Array[float] = []
var _left := 0.0


func _init(points: Array[Vector3], push: Vector3) -> void:
	at = points.duplicate()
	for s: Array in STICKS: _length.append(at[s[0]].distance_to(at[s[1]]))
	for i in at.size():
		var share := 0.75
		if i in [CHEST, HEAD, SH_R, SH_L]: share = 1.35
		elif i in [KN_R, KN_L, FT_R, FT_L]: share = 0.35
		var v := push * share + Vector3(randf_range(-1, 1), randf_range(-0.3, 1), randf_range(-1, 1)) * push.length() * 0.14
		_old.append(at[i] - v * STEP)


func step(delta: float, tether: Vector2, pull: float) -> void:
	_left = minf(_left + delta, 0.1)
	while _left >= STEP:
		_left -= STEP
		var drift := Vector3(tether.x - at[PELVIS].x, 0, tether.y - at[PELVIS].z) * pull * STEP
		for i in at.size():
			var move := (at[i] - _old[i]) * 0.992
			_old[i] = at[i]
			at[i] += move + Vector3(0, -15.0 * STEP * STEP, 0) + drift
		for n in 8:
			for k in STICKS.size(): _hold(STICKS[k][0], STICKS[k][1], _length[k], false)
			for s: Array in SPREAD: _hold(s[0], s[1], s[2], true)
			_collide()


func _hold(a: int, b: int, length: float, only_apart: bool) -> void:
	var d := at[b] - at[a]
	var now := d.length()
	if now < 0.0001 or (only_apart and now >= length): return
	var fix := d * (0.5 * (now - length) / now)
	at[a] += fix
	at[b] -= fix


func _collide() -> void:
	for i in at.size():
		var r := 0.13 if i in [PELVIS, CHEST, HEAD, HIP_R, HIP_L, SH_R, SH_L] else 0.06
		if at[i].y < r:
			at[i].y = r
			_old[i].x = lerpf(_old[i].x, at[i].x, 0.045)   # sand drag
			_old[i].z = lerpf(_old[i].z, at[i].z, 0.045)
		var flat := Vector2(at[i].x, at[i].z)
		var limit := CombatSim.ARENA_RADIUS + 0.2 - r
		if flat.length() > limit:
			flat = flat.limit_length(limit)
			at[i].x = flat.x
			at[i].z = flat.y
