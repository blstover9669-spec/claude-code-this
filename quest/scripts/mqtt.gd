class_name MqttClient
extends RefCounted
## A tiny MQTT 3.1.1 client over WebSockets (QoS 0 only): connect, subscribe,
## publish, keep alive, reconnect. Used to find rooms and to introduce players
## to each other through free public brokers (no account, no server of ours).

signal message(topic: String, payload: PackedByteArray)

const KEEPALIVE := 30
const RETRY_MIN := 2.0
const RETRY_MAX := 20.0

var url := ""
var client_id := ""
var ws: WebSocketPeer
var connected := false
var subs: Array[String] = []
var buf := PackedByteArray()
var retry_at := 0.0
var retry_wait := RETRY_MIN
var ping_at := 0.0
var last_rx := 0.0
var next_pid := 1
## seconds since the connection was last up (for "can't reach anyone")
var down_since := 0.0


func _init(p_url: String, p_client_id: String) -> void:
	url = p_url
	client_id = p_client_id


func subscribe(topic: String) -> void:
	if not subs.has(topic):
		subs.append(topic)
	if connected:
		_send_subscribe(topic)


func unsubscribe(topic: String) -> void:
	subs.erase(topic)
	if connected:
		var body := PackedByteArray()
		body.append_array(_u16(_pid()))
		body.append_array(_str(topic))
		_send(0xA2, body)


## (build 77: `retain`: the board keeps it for anyone who comes later; an
## empty kept one takes the old one away)
func publish(topic: String, payload: PackedByteArray, retain := false) -> void:
	if not connected:
		return
	var body := _str(topic)
	body.append_array(payload)
	_send(0x31 if retain else 0x30, body)


func poll(now: float) -> void:
	if ws == null:
		if now >= retry_at:
			_open(now)
		return
	ws.poll()
	var st := ws.get_ready_state()
	if st == WebSocketPeer.STATE_OPEN:
		if ws.has_meta("fresh"):
			ws.remove_meta("fresh")
			_send_connect()
		while ws.get_available_packet_count() > 0:
			buf.append_array(ws.get_packet())
			last_rx = now
		_parse(now)
		if connected and now >= ping_at:
			ping_at = now + KEEPALIVE * 0.5
			_send(0xC0, PackedByteArray())
		if connected and now - last_rx > KEEPALIVE * 1.5:
			_drop(now) # the broker went quiet
	elif st == WebSocketPeer.STATE_CLOSED:
		_drop(now)


func close() -> void:
	if ws:
		if connected:
			_send(0xE0, PackedByteArray())
		ws.close()
	ws = null
	connected = false


func _open(now: float) -> void:
	ws = WebSocketPeer.new()
	ws.supported_protocols = PackedStringArray(["mqtt"])
	ws.inbound_buffer_size = 1 << 18
	var err := ws.connect_to_url(url, TLSOptions.client() if url.begins_with("wss") else null)
	if err != OK:
		ws = null
		retry_at = now + retry_wait
		retry_wait = minf(retry_wait * 2.0, RETRY_MAX)
		return
	ws.set_meta("fresh", true)
	buf.clear()
	last_rx = now


func _drop(now: float) -> void:
	if connected:
		down_since = now
	connected = false
	if ws:
		ws.close()
	ws = null
	retry_at = now + retry_wait
	retry_wait = minf(retry_wait * 2.0, RETRY_MAX)


func _send_connect() -> void:
	var body := _str("MQTT")
	body.append(4) # protocol level 3.1.1
	body.append(0x02) # clean session
	body.append_array(_u16(KEEPALIVE))
	body.append_array(_str(client_id))
	_send(0x10, body)


func _send_subscribe(topic: String) -> void:
	var body := _u16(_pid())
	body.append_array(_str(topic))
	body.append(0) # QoS 0
	_send(0x82, body)


func _send(first: int, body: PackedByteArray) -> void:
	if ws == null or ws.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return
	var pkt := PackedByteArray([first])
	var n := body.size()
	while true:
		var b := n % 128
		n = n / 128
		if n > 0:
			b |= 0x80
		pkt.append(b)
		if n == 0:
			break
	pkt.append_array(body)
	ws.put_packet(pkt)


## Pull whole MQTT packets out of the byte stream.
func _parse(now: float) -> void:
	while buf.size() >= 2:
		var mult := 1
		var length := 0
		var i := 1
		var done := false
		while i < buf.size() and i <= 4:
			var b := buf[i]
			length += (b & 0x7F) * mult
			mult *= 128
			i += 1
			if (b & 0x80) == 0:
				done = true
				break
		if not done or buf.size() < i + length:
			return # wait for the rest
		var first := buf[0]
		var kind := first >> 4
		var body := buf.slice(i, i + length)
		buf = buf.slice(i + length)
		match kind:
			2: # CONNACK
				if body.size() >= 2 and body[1] == 0:
					connected = true
					retry_wait = RETRY_MIN
					ping_at = now + KEEPALIVE * 0.5
					for t in subs:
						_send_subscribe(t)
				else:
					_drop(now)
					return
			3: # PUBLISH (we subscribe at QoS 0, but skip a packet id if one comes)
				if body.size() >= 2:
					var tl := (body[0] << 8) | body[1]
					var start := 2 + tl
					if ((first >> 1) & 3) > 0:
						start += 2
					if start <= body.size():
						message.emit(body.slice(2, 2 + tl).get_string_from_utf8(), body.slice(start))


func _pid() -> int:
	next_pid = next_pid % 65535 + 1
	return next_pid


static func _u16(v: int) -> PackedByteArray:
	return PackedByteArray([(v >> 8) & 0xFF, v & 0xFF])


static func _str(s: String) -> PackedByteArray:
	var b := s.to_utf8_buffer()
	var out := _u16(b.size())
	out.append_array(b)
	return out
