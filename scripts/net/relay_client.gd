class_name RelayClient
extends RefCounted
## Framed TCP connection to relay/relay.py.

signal entered(code: String, id: int)
signal received(from: int, message: Array)
signal peer_joined(id: int)
signal peer_left(id: int)
signal lost(reason: String)

const MAX_FRAME := 32 * 1024

var active := false
var _tcp: StreamPeerTCP
var _hello := {}
var _greeted := false
var _in := PackedByteArray()
var _waited := 0.0
var _quiet := 0.0


func open(host: String, port: int, hello: Dictionary) -> void:
	close()
	_tcp = StreamPeerTCP.new()
	_hello = hello
	_greeted = false
	_in.clear()
	_waited = 0.0
	active = true
	if _tcp.connect_to_host(host, port) != OK: _fail("Could not reach the server.")


func close() -> void:
	if _tcp: _tcp.disconnect_from_host()
	_tcp = null
	active = false


func send(target: int, message: Array) -> void:
	if not active or not _greeted: return
	var body := PackedByteArray([target])
	body.append_array(var_to_bytes(message))
	_write(body)


func poll(delta: float) -> void:
	if not active: return
	_tcp.poll()
	var status := _tcp.get_status()
	if status == StreamPeerTCP.STATUS_CONNECTING:
		_waited += delta
		if _waited > 8.0: _fail("The server did not answer.")
		return
	if status == StreamPeerTCP.STATUS_CONNECTED:
		if not _greeted:
			_greeted = true
			_tcp.set_no_delay(true)
			_write(JSON.stringify(_hello).to_utf8_buffer())
		_quiet += delta
		if _quiet > 5.0: _write(PackedByteArray([255]))
		var ready := _tcp.get_available_bytes()
		if ready > 0: _in.append_array(_tcp.get_data(ready)[1])
	_read_frames()
	if active and status != StreamPeerTCP.STATUS_CONNECTED:
		_fail("Could not reach the server." if not _greeted else "Connection lost.")


func _write(body: PackedByteArray) -> void:
	var frame := PackedByteArray()
	frame.resize(4)
	frame.encode_u32(0, _swap(body.size()))
	frame.append_array(body)
	_tcp.put_data(frame)
	_quiet = 0.0


func _swap(v: int) -> int:
	return ((v & 0xff) << 24) | ((v & 0xff00) << 8) | ((v >> 8) & 0xff00) | ((v >> 24) & 0xff)


func _read_frames() -> void:
	var at := 0
	while active and _in.size() - at >= 4:
		var size := _swap(_in.decode_u32(at))
		if size < 1 or size > MAX_FRAME:
			_fail("Bad data from the server.")
			return
		if _in.size() - at - 4 < size: break
		var from := _in[at + 4]
		var payload := _in.slice(at + 5, at + 4 + size)
		at += 4 + size
		if from == 0: _control(payload)
		else:
			var message: Variant = bytes_to_var(payload)   # plain data only, objects are refused
			if message is Array and not message.is_empty(): received.emit(from, message)
	if at > 0: _in = _in.slice(at)


func _control(payload: PackedByteArray) -> void:
	var m: Variant = JSON.parse_string(payload.get_string_from_utf8())
	if not m is Dictionary: return
	if m.has("error"): _fail(str(m.error))
	elif m.has("closed"): _fail(str(m.closed))
	elif m.has("code"): entered.emit(str(m.code), int(m.id))
	elif m.has("joined"): peer_joined.emit(int(m.joined))
	elif m.has("left"): peer_left.emit(int(m.left))


func _fail(reason: String) -> void:
	close()
	lost.emit(reason)
