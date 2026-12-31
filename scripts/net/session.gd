class_name Session
extends Node
## Lobby membership and message handling. The host owns the fight; everyone else sends inputs.

signal lobby_changed
signal ended(reason: String)
signal rejoined(peer: int)
signal fight_started(index: int, roster: Array, my_id: int, stamp: int)
signal snapshot(stamp: int, time: float, fighters: Array, ack: int, own: Array, events: Array)
signal sent_to_lobby
signal slots(offers: Array)      ## client: my slot machine result
signal picks_changed
signal go(stamp: int, count: float)   ## everyone has loaded: start after this many seconds

enum Role { NONE, HOST, CLIENT }

const VERSION := 4
const CHOICE_TIME := 45.0   ## after this, the host picks for anyone who has not
const WANTS := ["", "light", "dodge", "a1", "a2", "a3", "ult"]
const CLOTHS := ["8f1d1d", "1f4a7a", "5d7a24", "6a2f7d"]

var role: int = Role.NONE
var code := ""
var my_name := "Gladiator"
var token := ""
var my_style := "player"
var players: Dictionary = {}   ## host only: peer -> {name, token, online, fighter, queue, last, ack, view}
var lobby: Array = []          ## [{name, online}] shown to everyone
var relay := RelayClient.new()
var _host_name := ""
var _port := 0


func _ready() -> void:
	var where: Dictionary = DB._load("res://data/network.json")
	_host_name = where.host
	_port = int(where.port)
	var cfg := ConfigFile.new()
	cfg.load("user://player.cfg")
	my_name = clean_name(cfg.get_value("player", "name", "Gladiator"))
	set_style(str(cfg.get_value("player", "style", "player")), false)
	token = str(cfg.get_value("player", "token", ""))
	if token.length() != 32:
		token = Crypto.new().generate_random_bytes(16).hex_encode()
		save_name(my_name)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--relay="):
			_host_name = arg.get_slice("=", 1).get_slice(":", 0)
			_port = int(arg.get_slice(":", 1))
		if arg.begins_with("--name="): my_name = arg.get_slice("=", 1)
	relay.entered.connect(_on_entered)
	relay.received.connect(_on_received)
	relay.peer_left.connect(_on_left)
	relay.lost.connect(func(reason: String) -> void:
		role = Role.NONE
		ended.emit(reason))


func _process(delta: float) -> void:
	relay.poll(delta / maxf(Engine.time_scale, 0.01))


func online() -> bool: return role != Role.NONE
func hosting() -> bool: return role == Role.HOST


static func clean_name(raw: Variant) -> String:
	var out := ""
	for c in str(raw).strip_edges().left(14):
		if c.unicode_at(0) >= 32 and c != "[" and c != "]": out += c
	return out if out != "" else "Gladiator"


func save_name(value: String) -> void:
	my_name = clean_name(value)
	var cfg := ConfigFile.new()
	cfg.set_value("player", "name", my_name)
	cfg.set_value("player", "token", token)
	cfg.set_value("player", "style", my_style)
	cfg.save("user://player.cfg")


func set_style(style: String, tell := true) -> void:
	if not style in DB.STYLES: style = "player"
	my_style = style
	if not tell: return
	save_name(my_name)
	if hosting(): _refresh_lobby()
	elif online(): relay.send(1, ["style", style])


func host() -> void:
	role = Role.HOST
	players.clear()
	relay.open(_host_name, _port, {"op": "host"})


func join(p_code: String) -> void:
	role = Role.CLIENT
	code = p_code.strip_edges().to_upper()
	relay.open(_host_name, _port, {"op": "join", "code": code})


func leave() -> void:
	relay.close()
	role = Role.NONE
	players.clear()


func _on_entered(p_code: String, _id: int) -> void:
	code = p_code
	if hosting(): _refresh_lobby()
	else: relay.send(1, ["hello", VERSION, my_name, token, my_style])


func _on_left(peer: int) -> void:
	if not players.has(peer): return
	players[peer].online = false
	if int(players[peer].fighter) == 0: players.erase(peer)
	_refresh_lobby()


func _refresh_lobby() -> void:
	lobby = [{"name": my_name + " (host)", "online": true, "style": my_style}]
	for p: Dictionary in players.values(): lobby.append({"name": p.name, "online": p.online, "style": p.style})
	relay.send(0, ["lobby", lobby])
	lobby_changed.emit()


## Peers that will take part in the next fight, in lobby order.
func gather() -> Array:
	for peer: int in players.keys():
		if not players[peer].online: players.erase(peer)
	_refresh_lobby()
	return players.keys()


func begin_fight(index: int, roster: Array, ids: Dictionary, stamp: int) -> void:
	for peer: int in players:
		players[peer].fighter = ids[peer]
		players[peer].queue.clear()
		players[peer].last = FighterInput.new()
		players[peer].ack = 0
		players[peer].view = 0.0
		players[peer].ready = false
		relay.send(peer, ["start", index, roster, ids[peer], stamp])


## Names of players who are still loading. Anyone who drops out is no longer waited for.
func still_loading() -> Array:
	var out: Array = []
	for p: Dictionary in players.values():
		if p.online and int(p.fighter) != 0 and not p.ready: out.append(p.name)
	return out


func clear_boons() -> void:
	for p: Dictionary in players.values():
		p.boons = []
		p.offers = []


## Host: spin a machine for everyone who was in the fight.
func offer_all(rng: RandomNumberGenerator) -> void:
	_choice_left = CHOICE_TIME
	for peer: int in players:
		if int(players[peer].fighter) == 0: continue
		players[peer].offers = Boons.roll(rng)
		relay.send(peer, ["slots", players[peer].offers])


func choosing() -> Array:
	return players.values().filter(func(p: Dictionary) -> bool: return p.online and not p.offers.is_empty()).map(func(p: Dictionary) -> String: return p.name)


func tick_choices(delta: float) -> void:
	if choosing().is_empty(): return
	_choice_left -= delta
	if _choice_left <= 0.0: settle_choices()


func settle_choices() -> void:
	for p: Dictionary in players.values():
		if p.offers.is_empty(): continue
		p.boons.append(Boons.best(p.offers))
		p.offers = []
	picks_changed.emit()


func send_go(count: float) -> void:
	for peer: int in players:
		if int(players[peer].fighter) != 0: relay.send(peer, ["go", stamp_now, count])


func report_ready(stamp: int) -> void:
	relay.send(1, ["ready", stamp])


func to_lobby() -> void:
	for p: Dictionary in players.values(): p.fighter = 0
	relay.send(0, ["back"])


## Next input for a remote player. A lost or late one repeats movement, never an action.
func next_input(peer: int) -> FighterInput:
	var p: Dictionary = players[peer]
	if p.queue.is_empty():
		p.last.want = ""
		if not p.online: p.last = FighterInput.new()
		return p.last
	var want := ""
	while p.queue.size() > 5:   # caught up after a stall: skip ahead but keep the action
		var skipped: Array = p.queue.pop_front()
		if skipped[2].want != "": want = skipped[2].want
	var item: Array = p.queue.pop_front()
	p.ack = item[0]
	p.view = item[1]
	p.last = item[2]
	if p.last.want == "": p.last.want = want
	return p.last


func send_input(stamp: int, seq: int, view: float, input: FighterInput) -> void:
	relay.send(1, ["in", stamp, seq, view, input.pack()])


func send_snapshot(peer: int, stamp: int, time: float, fighters: Array, own: Array, events: Array) -> void:
	relay.send(peer, ["snap", stamp, time, fighters, players[peer].ack, own, events])


func _on_received(from: int, m: Array) -> void:
	if hosting(): _host_receive(from, m)
	elif from == 1: _client_receive(m)


## Everything here comes from another computer, so check it before using it.
func _host_receive(from: int, m: Array) -> void:
	if m[0] is String and m[0] == "hello" and m.size() == 5 and not players.has(from):
		if not m[1] is int or m[1] != VERSION:
			relay.send(from, ["refuse", "Different game version. Everyone needs the same download."])
			return
		var returning := 0
		for peer: int in players:
			if not players[peer].online and players[peer].token == str(m[3]): returning = peer
		if returning:
			players[from] = players[returning]
			players.erase(returning)
			players[from].online = true
			players[from].ready = false
			players[from].admitted = 0   # let back in once they have loaded again
			players[from].queue.clear()
			players[from].ack = 0
		else:
			players[from] = {"name": clean_name(m[2]), "token": str(m[3]).left(64), "online": true, "fighter": 0, "ready": false,
				"style": m[4] if m[4] is String and m[4] in DB.STYLES else "player",
				"boons": [], "offers": [], "queue": [], "last": FighterInput.new(), "ack": 0, "view": 0.0}
		_refresh_lobby()
		if returning and int(players[from].fighter) != 0:
			rejoined.emit(from)
			if not players[from].offers.is_empty(): relay.send(from, ["slots", players[from].offers])
	elif m[0] is String and m[0] == "style" and m.size() == 2 and players.has(from):
		if m[1] is String and m[1] in DB.STYLES: players[from].style = m[1]
		_refresh_lobby()
	elif m[0] is String and m[0] == "pick" and m.size() == 2 and players.has(from):
		var had: Array = players[from].offers
		if m[1] is int and m[1] >= 0 and m[1] < had.size():
			players[from].boons.append(had[m[1]])
			players[from].offers = []
			picks_changed.emit()
	elif m[0] is String and m[0] == "ready" and m.size() == 2 and players.has(from):
		if m[1] is int and m[1] == stamp_now:
			players[from].ready = true
	elif m[0] is String and m[0] == "in" and m.size() == 5 and players.has(from):
		var p: Dictionary = players[from]
		if m[1] is int and m[1] == stamp_now and m[2] is int and m[3] is float and is_finite(m[3]) and valid_input(m[4]) and p.queue.size() < 120:
			p.queue.append([m[2], m[3], FighterInput.unpack(m[4])])


var _choice_left := 0.0
var stamp_now := 0   ## id of the current fight, so late packets from the last one are ignored


static func valid_input(a: Variant) -> bool:
	return a is Array and a.size() == 6 and a[0] is Vector2 and a[0].is_finite() and a[1] is float and is_finite(a[1]) \
		and a[2] is String and a[2] in WANTS and a[3] is bool and a[4] is bool and a[5] is bool


func _client_receive(m: Array) -> void:
	match m[0]:
		"lobby":
			if m.size() == 2 and m[1] is Array:
				lobby = m[1]
				lobby_changed.emit()
		"refuse":
			leave()
			ended.emit(str(m[1]))
		"start": if m.size() == 5: fight_started.emit(m[1], m[2], m[3], m[4])
		"snap": if m.size() == 7: snapshot.emit(m[1], m[2], m[3], m[4], m[5], m[6])
		"go": if m.size() == 3: go.emit(m[1], float(m[2]))
		"slots": if m.size() == 2 and m[1] is Array and m[1].size() == 3 and m[1].all(Boons.valid): slots.emit(m[1])
		"back": sent_to_lobby.emit()
