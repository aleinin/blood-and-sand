class_name Tutorial
extends RefCounted
## Practice fight that teaches every sign, one lesson at a time. It drives the partner and judges the player.
## Nobody can die here. "counts" lists what moves a lesson forward, "miss" explains what went wrong.

const LESSONS := [
	{"sign": "mark_gold", "title": "The mark on the sand", "goal": 3, "counts": ["hit"],
		"text": "The white shape in front of you is exactly what your next attack will hit. It turns gold when an enemy is inside.",
		"task": "Get close until the mark turns gold, then left click. Land 3 hits."},
	{"sign": "white", "title": "White circle: a normal attack", "goal": 2, "counts": ["guard", "avoid"], "attack": "tiro_slash",
		"text": "This sign appears above an enemy who is about to strike. The ring shrinks, and the blow lands when it closes. You can block, parry or dodge it.",
		"task": "Face him and hold right click to block. Stop 2 attacks.",
		"miss": {"hit": "He got you. Hold right click before the ring closes, and face him."}},
	{"sign": "white", "title": "Perfect timing", "goal": 1, "counts": ["perfect"], "attack": "tiro_slash", "slow": 1.25,
		"text": "Tap right click just before the ring closes for a PERFECT PARRY, or press Space just before it closes for a PERFECT DODGE.\nBoth charge your ultimate a lot and light up COUNTER READY: your next hit does extra damage.",
		"task": "Get 1 perfect parry or perfect dodge.",
		"miss": {"block": "Too early. Let go, then tap right when the ring is about to close.", "parry": "So close! That was a parry. Tap a touch later for a perfect one.", "hit": "Too late. Tap just before the ring closes.", "avoid": "You were clear of it. Stay close and time it."}},
	{"sign": "yellow", "title": "Yellow triangle: a heavy blow", "goal": 1, "counts": ["parry", "perfect", "avoid"], "attack": "tiro_overhead",
		"text": "Holding block against this fills your POSTURE bar fast. When that bar is full your guard breaks and you are helpless for a moment.",
		"task": "Parry it (tap right click late) or dodge it (Space). Do it once.",
		"miss": {"block": "Blocked, but look how much your posture filled. Parry or dodge instead.", "hit": "That one hurts. Press Space as the ring closes."}},
	{"sign": "red", "title": "Red cross: cannot be blocked", "goal": 1, "counts": ["perfect", "avoid"], "attack": "tiro_rush", "run_up": 3.2,
		"text": "Nothing stops this one, not even a shield. The red shape on the sand shows where it will hit. Get out of it.",
		"task": "Dodge sideways: hold A or D and press Space. Avoid it once.",
		"miss": {"hit": "Blocking does not work on red. Hold A or D and press Space."}},
	{"sign": "blue", "title": "Blue square: braced", "goal": 1, "counts": ["guard", "avoid"], "attack": "tiro_slash", "after_brace": true,
		"text": "Hit an enemy a few times in a row and he glows blue. He is BRACED: your hits still hurt, but they no longer interrupt him, and he is about to strike back.",
		"task": "Hit him until he turns blue, then block or dodge his answer.",
		"miss": {"hit": "Blue means it is his turn. Stop attacking and defend."}},
	{"sign": "broken", "title": "Broken: strike now", "goal": 1, "counts": ["crit"], "posture": 0.75,
		"text": "Enemies have two bars. Red is health. Gold is balance, and it fills when you hit or parry them.\nWhen gold is full they are BROKEN: helpless, and every hit is a CRITICAL for double damage.",
		"task": "His gold bar is nearly full. Break him, then land a critical."},
	{"style": "player", "sign": "mark_orange", "title": "Your shield's gift: the riposte", "goal": 1, "counts": ["riposte"], "attack": "tiro_slash",
		"text": "After you block or parry anything, your mark turns orange for a moment. Your next attack is then a RIPOSTE: fast, strong, and it knocks the enemy down.",
		"task": "Block an attack, then left click straight away.",
		"miss": {"hit": "Block first with right click, then attack."}},
	{"style": "dual", "sign": "frenzy", "title": "Your swords' gift: frenzy", "goal": 4, "counts": ["frenzy"],
		"text": "Each hit lights up one FRENZY bar at the bottom of the screen. Each bar makes you 4% faster and stronger, up to six. Getting hit, or 3 seconds without landing one, loses them all.",
		"task": "Keep hitting until 4 bars are lit."},
	{"style": "net", "sign": "net", "title": "Your net's gift: the snare", "goal": 1, "counts": ["snared"],
		"text": "A netted enemy is SNARED: stuck in place, and he takes 20% more damage. Abilities sit on Q, E and F, and the circle at the bottom shows when each is ready again.",
		"task": "Aim at him and press Q to throw your net."},
	{"sign": "ult", "title": "Your ultimate", "goal": 1, "counts": ["ult"], "ult": true, "rest": 3.5,
		"text": "The big circle at the bottom fills as you fight, fastest from perfect parries and perfect dodges. When it glows and shows R, your ultimate is ready.",
		"task": "It is ready now. Get close and press R."},
]

var me: Fighter
var partner: Fighter
var lessons: Array = []
var at := 0
var progress := 0
var done := false
var note := ""         ## what went wrong last time
var _rest := 0.0       ## time left before the next lesson
var _pause := 1.0      ## time until the partner attacks again
var _touched := false
var _judged := 0
var _answering := false


func _init(p_me: Fighter, p_partner: Fighter) -> void:
	me = p_me
	partner = p_partner
	lessons = LESSONS.filter(func(l: Dictionary) -> bool: return l.get("style", me.kind) == me.kind)
	begin(0)


func lesson() -> Dictionary: return lessons[at]
func finished() -> bool: return at >= lessons.size()
func ready_for_next() -> bool: return done and _rest <= 0.0


func begin(index: int) -> void:
	at = index
	progress = 0
	done = false
	note = ""
	_pause = 1.0
	_touched = false
	_answering = false
	if finished(): return
	_judged = partner.attack_serial
	for f: Fighter in [me, partner]:
		f._enter(Fighter.State.MOVE)
		f.pos = Vector2(0, 1.6) if f == me else Vector2(0, -2.0)
		f.prev_pos = f.pos
		f.yaw = 0.0 if f == me else PI
		f.vel = Vector2.ZERO
		f.health = f.max_health()
		f.stamina = f.max_stamina()
		f.posture = 0.0
		f.exhausted = false
		f.braced = 0.0
		f.riposte = 0.0
		f.counter = 0.0
		f.frenzy = 0
		f.cooldowns.clear()
		f._staggers = 0
		f._buffer = ""
	me.ult = Fighter.ULT_MAX if lesson().get("ult", false) else 0.0
	partner.speed_scale = lesson().get("slow", 1.0)


## Called before each step of the fight. Returns what the partner does.
func think(dt: float) -> FighterInput:
	me.pos = me.pos.limit_length(8.5)   # practice happens in the middle, never pinned to the wall
	me.health = maxf(me.health, me.max_health() * 0.5)
	partner.health = maxf(partner.health, partner.max_health() * 0.5)
	partner.stamina = partner.max_stamina()
	var l := lesson()
	if l.has("posture") and partner.state != Fighter.State.BROKEN: partner.posture = maxf(partner.posture, partner.max_posture() * float(l.posture))
	if l.has("attack") and not done:   # defending is the lesson: no abilities, and he must get to swing
		partner.posture = 0.0
		me.ult = 0.0
		for slot: String in ["a1", "a2", "a3"]: me.cooldowns[me.def.moves[slot]] = 0.5
	var i := FighterInput.new()
	var to := me.pos - partner.pos
	i.yaw = atan2(-to.x, -to.y)
	if partner.state == Fighter.State.MOVE and partner.pos.length() > 7.5:   # come back to where he can be reached
		i.move = -partner.pos.normalized()
		if not done: return i
	if done:
		_rest -= dt
		return i
	if not l.has("attack") or (l.get("after_brace", false) and not _answering): return i
	if partner.state != Fighter.State.MOVE: return i
	if me.state in [Fighter.State.STAGGER, Fighter.State.DOWN, Fighter.State.BROKEN]:   # let them get up first
		_pause = maxf(_pause, 0.7)
		return i
	_pause -= dt
	var reach := minf(4.0, partner.range_of(l.attack) * 0.88)
	if l.has("run_up"):   # back off toward the middle first, so there is always room to charge
		var side := -me.pos.normalized() if me.pos.length() > 5.0 else -to.normalized()
		var go := me.pos + side * float(l.run_up) - partner.pos
		if go.length() > 0.7:
			i.move = go.limit_length(1.0)
			return i
		reach = 9.0
	if to.length() > reach: i.move = to.normalized()
	elif _pause <= 0.0:
		i.want = l.attack
		_pause = 1.1
		_touched = false
	return i


## Called after each step with what happened in it.
func watch(events: Array) -> void:
	if done: return
	var l := lesson()
	for e: Dictionary in events:
		if e.who == me.id and e.from == partner.id:
			match e.type:
				"hit", "block":
					_touched = true
					_miss(e.type)
					if e.type == "block": _credit("guard")
				"parry", "perfect_parry", "perfect_dodge":
					_judged = partner.attack_serial   # already counted, so not an "avoid" as well
					_credit("guard")
					_credit("parry" if e.type == "parry" else "perfect")
					if e.type == "parry": _miss("parry")
		elif e.who == me.id and e.type == "ult": _credit("ult")
		elif e.who == partner.id:
			if e.type == "braced":
				_answering = true
				_pause = 0.0
			if e.from != me.id: continue
			if e.type == "snared": _credit("snared")
			if e.type == "hit":
				_credit("hit")
				if e.crit: _credit("crit")
				if me.moves_to("riposte", me.attack_id): _credit("riposte")
	if "frenzy" in l.counts:
		progress = maxi(progress, me.frenzy)
		if progress >= int(l.goal): _finish()
	if partner.attack_phase() == 2 and partner.attack_serial != _judged:   # his swing is over: did it touch me?
		_judged = partner.attack_serial
		if not _touched:
			_credit("avoid")
			_miss("avoid")


func _miss(what: String) -> void:
	if not done and lesson().get("miss", {}).has(what): note = lesson().miss[what]


func _credit(what: String) -> void:
	if done or not what in lesson().counts: return
	progress += 1
	note = ""
	if progress >= int(lesson().goal): _finish()


func _finish() -> void:
	done = true
	note = ""
	_rest = lesson().get("rest", 1.4)
