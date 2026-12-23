class_name Net
extends Node
## A room on the local network: connection, admission, and who sits where. The host's
## copy of the room is the only one that counts. Nothing listens until a room is opened.

signal changed  ## the room looks different
signal joined
signal closed(reason: String)
signal starting(plan: Dictionary)
signal stopped  ## the host ended the match early
signal events(list: Array)
signal snapshot(b: PackedByteArray)
signal left(seat: int)

enum Role { OFF, HOST, GUEST }

const SIZES := [1, 2, 3, 5, 8]
const GUEST_MAX_PACKET := 256
const RATE := 200.0  ## packets a second a guest may send; the game needs 60
const TRIES := 5  ## wrong codes from one address before it has to wait
const LOCKOUT := 60.0

var role := Role.OFF
var code := ""
var my_seat := 0
var room := {}  ## {map, mode, team_size, difficulty, playing}
var people: Array = []  ## {seat, name, team, ready, primary, skin, title, loaded}
var relay: NetHost
var game_on := false  ## guests: the match scene exists and takes events
var lag_ms := 0  ## tests: delay and loss added to everything sent
var loss := 0.0

var _peer: ENetMultiplayerPeer
var _secret := 0
var _guests := {}  ## connection -> {seat, nonce, t, tokens, junk}
var _bans := {}  ## address -> [wrong tries, time left]
var _next_seat := 2
var _go := false
var _nonce := PackedByteArray()
var _join_t := 0.0
var _held: Array = []  ## events that arrived before the scene was ready
var _late: Array = []
var _crypto := Crypto.new()


func _init() -> void:
	process_physics_priority = -10


## Addresses a friend on the same network can reach, most likely one first.
static func addresses() -> Array:
	var out := []
	for i in 4:
		for ip in IP.get_local_addresses():
			if Wire.range_of(ip) == i and not ip in out:
				out.append(ip)
	return out


func active() -> bool:
	return role != Role.OFF


func is_host() -> bool:
	return role == Role.HOST


func me() -> Dictionary:
	return person(my_seat)


func person(seat: int) -> Dictionary:
	for p in people:
		if p.seat == seat:
			return p
	return {}


# ---- opening and joining

func open_room(ip: String) -> String:
	close()
	if Wire.range_of(ip) < 0:
		return "연결된 공유기나 와이파이가 없어요"
	# a fresh key for every room, never written to disk
	var key := _crypto.generate_rsa(2048)
	var cert := _crypto.generate_self_signed_certificate(key, "CN=room", "20240101000000", "20450101000000")
	for i in Wire.PORTS:
		_peer = ENetMultiplayerPeer.new()
		_peer.set_bind_ip(ip)
		if _peer.create_server(Wire.PORT + i, 20) == OK and _peer.host.dtls_server_setup(TLSOptions.server(key, cert)) == OK:
			_secret = _crypto.generate_random_bytes(4).decode_u32(0) & 0x1fffff
			code = Wire.make_code(ip, Wire.PORT + i, _secret)
			break
		_peer = null
	if _peer == null:
		return "방을 열지 못했어요. 게임이 이미 여러 개 켜져 있는지 확인해 주세요"
	role = Role.HOST
	my_seat = 1
	room = {map = Settings.map, mode = Settings.mode, team_size = Settings.team_size, difficulty = Settings.difficulty, playing = false}
	people = [_person(1, Settings.nick, 0)]
	people[0].merge({ready = true, primary = Settings.primary, skin = Shop.worn.skin, title = Shop.worn.title}, true)
	_peer.peer_connected.connect(_on_guest)
	_peer.peer_disconnected.connect(_on_guest_gone)
	joined.emit()
	changed.emit()
	return ""


func join(text: String) -> String:
	close()
	var to := Wire.read_code(text)
	if to.is_empty():
		return "방 코드는 글자와 숫자 10자리예요"
	_peer = ENetMultiplayerPeer.new()
	# The certificate is made per room, so there is nothing to check it against; both
	# sides prove they know the code instead.
	if _peer.create_client(to.ip, to.port) != OK or _peer.host.dtls_client_setup("room", TLSOptions.client_unsafe()) != OK:
		_peer = null
		return "연결을 시작하지 못했어요"
	role = Role.GUEST
	_secret = to.secret
	_join_t = 8.0
	return ""


func close(reason := "") -> void:
	var was := role
	if _peer:
		if role == Role.HOST:
			_peer.host.flush()
		_peer.close()
	_peer = null
	role = Role.OFF
	relay = null
	code = ""
	my_seat = 0
	people = []
	room = {}
	game_on = false
	_guests = {}
	_bans = {}
	_held = []
	_late = []
	_next_seat = 2
	_join_t = 0.0
	if was != Role.OFF and reason != "":
		closed.emit(reason)


func _person(seat: int, name: String, team: int) -> Dictionary:
	return {seat = seat, name = name, team = team, ready = false, primary = "rifle", skin = "skin_plain", title = "title_rookie", loaded = false}


# ---- sending

func send(seat: int, b: PackedByteArray, sure := true) -> void:
	if role == Role.GUEST:
		_put(1, b, sure)
		return
	for id in _guests:
		if _guests[id].seat == seat:
			_put(id, b, sure)
			return


func _all(b: PackedByteArray) -> void:
	for id in _guests:
		if _guests[id].seat:
			_put(id, b, true)


func _put(id: int, b: PackedByteArray, sure: bool) -> void:
	if lag_ms > 0 or loss > 0.0:
		if sure or randf() >= loss:
			_late.append([Time.get_ticks_msec() + lag_ms, id, b, sure])
		return
	_put_now(id, b, sure)


func _put_now(id: int, b: PackedByteArray, sure: bool) -> void:
	if _peer == null or _peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return
	if role == Role.HOST and not _guests.has(id):
		return
	_peer.set_target_peer(id)
	_peer.transfer_mode = MultiplayerPeer.TRANSFER_MODE_RELIABLE if sure else MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED
	_peer.put_packet(b)


func _physics_process(dt: float) -> void:
	if _peer == null:
		return
	while _late.size() and _late[0][0] <= Time.get_ticks_msec():
		var e: Array = _late.pop_front()
		_put_now(e[1], e[2], e[3])
	_peer.poll()
	while _peer and _peer.get_available_packet_count() > 0:
		var from := _peer.get_packet_peer()
		var b := _peer.get_packet()
		if b.is_empty():
			continue
		if role == Role.HOST:
			_from_guest(from, b)
		elif from == 1:
			_from_host(b)
	if _peer == null:
		return
	if role == Role.HOST:
		_watch(dt)
	elif _peer.get_connection_status() == MultiplayerPeer.CONNECTION_DISCONNECTED:
		close("방과 연결이 끊어졌어요" if my_seat else "방에 연결하지 못했어요. 같은 와이파이인지, 코드가 맞는지 확인해 주세요")
	elif my_seat == 0:
		_join_t -= dt
		if _join_t <= 0.0:
			close("방을 찾지 못했어요. 같은 와이파이인지, 코드가 맞는지 확인해 주세요")


# ---- host

func _on_guest(id: int) -> void:
	var link := _peer.get_peer(id)
	var ip := link.get_remote_address()
	if Wire.range_of(ip) < 0 or (_bans.has(ip) and _bans[ip][0] >= TRIES):
		_peer.disconnect_peer(id, true)
		return
	link.set_timeout(32, 4000, 10000)
	var nonce := _crypto.generate_random_bytes(16)
	_guests[id] = {seat = 0, nonce = nonce, t = 6.0, tokens = RATE, junk = 0, ip = ip}
	_put(id, PackedByteArray([Wire.HELLO, Wire.VERSION]) + nonce, true)


func _on_guest_gone(id: int) -> void:
	if not _guests.has(id):
		return
	var seat: int = _guests[id].seat
	_guests.erase(id)
	if seat == 0:
		return
	people = people.filter(func(p): return p.seat != seat)
	if relay:
		relay.seats.erase(seat)
	left.emit(seat)
	share()


func _drop(id: int, why := "") -> void:
	if why != "":
		_put_now(id, Wire.pack(Wire.REFUSED, why), true)
	if _peer.get_peer(id):
		_peer.get_peer(id).peer_disconnect_later()
	_on_guest_gone(id)


func kick(seat: int) -> void:
	for id in _guests.keys():
		if is_host() and _guests[id].seat == seat and seat > 1:
			_drop(id, "방장이 내보냈어요")


func _watch(dt: float) -> void:
	for ip in _bans.keys():
		_bans[ip][1] -= dt
		if _bans[ip][1] <= 0.0:
			_bans.erase(ip)
	for id in _guests.keys():
		var g: Dictionary = _guests[id]
		g.tokens = minf(RATE, g.tokens + RATE * dt)
		if g.seat == 0:
			g.t -= dt
			if g.t <= 0.0:
				_drop(id)
		elif g.junk > 400:
			_drop(id, "비정상적인 통신이 감지되어 연결을 끊었어요")


func _from_guest(id: int, b: PackedByteArray) -> void:
	if not _guests.has(id):
		return
	var g: Dictionary = _guests[id]
	g.tokens -= 1.0
	if g.tokens < 0.0 or b.size() > GUEST_MAX_PACKET:
		g.junk += 1
		return
	if g.seat == 0:
		_admit(id, g, b)
		return
	match b[0]:
		Wire.CMDS:
			var list := Wire.read_cmds(b)
			if list.is_empty():
				g.junk += 1
			elif relay and relay.seats.has(g.seat):
				relay.seats[g.seat].push(list)
		Wire.SEAT:
			var want := Wire.read_seat(b)
			if want.is_empty():
				g.junk += 1
			else:
				_set_seat(person(g.seat), want)
		Wire.LOADED:
			person(g.seat).loaded = true
		_:
			g.junk += 1


func _admit(id: int, g: Dictionary, b: PackedByteArray) -> void:
	var a := Wire.read_auth(b) if b[0] == Wire.AUTH else {}
	if a.is_empty():
		_drop(id, "게임 버전이 서로 달라요" if b[0] == Wire.AUTH else "")
		return
	if not _crypto.constant_time_compare(Wire.proof(_secret, "guest", g.nonce, a.nonce), a.mac):
		_bans[g.ip] = [_bans.get(g.ip, [0])[0] + 1, LOCKOUT]
		_drop(id, "방 코드가 맞지 않아요")
		return
	if people.size() >= MatchState.fighters(room.mode, room.team_size):
		_drop(id, "방이 가득 찼어요")
		return
	g.seat = _next_seat
	_next_seat += 1
	var counts := [0, 0]
	for p in people:
		counts[p.team] += 1
	people.append(_person(g.seat, _free_name(a.name), 0 if room.mode == "zombie" or counts[0] < counts[1] else 1))
	_put(id, Wire.pack(Wire.WELCOME, [Wire.proof(_secret, "host", a.nonce, g.nonce), g.seat]), true)
	share()


func _free_name(want: String) -> String:
	var name := want
	var n := 2
	while people.any(func(p): return p.name == name):
		name = "%s %d" % [want, n]
		n += 1
	return name


func _set_seat(p: Dictionary, want: Dictionary) -> void:
	p.primary = want.primary
	if relay and relay.seats.has(p.seat):
		relay.seats[p.seat].next_primary = want.primary
	if not room.playing:
		if room.mode != "zombie" and want.team != p.team and _count(want.team) < room.team_size:
			p.team = want.team
		p.skin = want.skin
		p.title = want.title
	p.ready = want.ready or p.seat == 1
	share()


func _count(team: int) -> int:
	return people.filter(func(p): return p.team == team).size()


## Any person, about themselves.
func choose(changes: Dictionary) -> void:
	var p := me()
	if p.is_empty():
		return
	var want := p.duplicate()
	want.merge(changes, true)
	if is_host():
		_set_seat(p, want)
	else:
		_put(1, Wire.seat(want.team, want.ready, want.primary, want.skin, want.title), true)


## Host only.
func set_rule(key: String, value) -> void:
	if not is_host() or room.playing:
		return
	if key == "team_size" and MatchState.fighters(room.mode, value) < people.size():
		return
	if key == "mode" and value != room.mode:
		if value == "zombie":  # one squad: it has to hold everyone
			var fit := SIZES.filter(func(n): return n >= people.size())
			if fit.is_empty():
				return
			room.team_size = maxi(room.team_size, fit[0])
			for p in people:
				p.team = 0
		elif room.mode == "zombie":
			for i in people.size():
				people[i].team = i % 2
	room[key] = value
	for t in 2:  # a smaller match may leave too many on one side
		for p in people:
			if p.team == t and _count(t) > room.team_size:
				p.team = 1 - t
	for p in people:
		p.ready = p.seat == 1
	share()


func share() -> void:
	if not is_host():
		return
	_all(Wire.pack(Wire.ROOM, [room, people]))
	changed.emit()


func can_start() -> bool:
	return is_host() and not room.playing and people.size() > 1 and people.all(func(p): return p.ready)


func start_match(p_seed := 0) -> void:
	if not is_host() or room.playing:
		return
	var r := RandomNumberGenerator.new()
	if p_seed:
		r.seed = p_seed
	else:
		r.randomize()
	var names := Game.NAMES.filter(func(n): return not people.any(func(p): return p.name == n))
	for i in range(names.size() - 1, 0, -1):
		var j := r.randi_range(0, i)
		var keep = names[i]
		names[i] = names[j]
		names[j] = keep
	var lineup := []
	for t in 1 if room.mode == "zombie" else 2:
		var side := people.filter(func(p): return p.team == t)
		for i in room.team_size:
			if i < side.size():
				var p: Dictionary = side[i]
				lineup.append({name = p.name, team = t, seat = p.seat, primary = p.primary, skin = p.skin, title = Shop.title(p.title)})
			else:
				lineup.append({name = names.pop_back() if names.size() else "봇 %d" % lineup.size(), team = t, seat = 0, primary = Game.bot_primary(r), skin = "skin_plain", title = ""})
	room.playing = true
	_go = false
	for p in people:
		p.loaded = false
	var plan := {map = room.map, mode = room.mode, team_size = room.team_size, difficulty = room.difficulty, seed = r.randi_range(1, 1 << 30), lineup = lineup}
	_all(Wire.pack(Wire.START, plan))
	share()
	starting.emit(plan)


## Host: the match is over or was ended; everyone may meet in the room again.
func finish_match(early: bool) -> void:
	relay = null
	if not is_host() or not room.get("playing", false):
		return
	room.playing = false
	for p in people:
		p.ready = p.seat == 1
	if early:
		_all(Wire.pack(Wire.STOP))
	share()


# ---- both, around loading

func mark_loaded() -> void:
	if is_host():
		me().loaded = true
	elif role == Role.GUEST:
		_put(1, PackedByteArray([Wire.LOADED]), true)


## True while someone is still loading. The host stops waiting after a while.
func waiting(for_secs: float) -> bool:
	if role == Role.OFF or _go:
		return false
	if is_host() and (for_secs > 25.0 or people.all(func(p): return p.loaded)):
		_go = true
		_all(Wire.pack(Wire.GO))
	return not _go


func take_events() -> void:
	game_on = true
	for list in _held:
		events.emit(list)
	_held = []


# ---- guest

func _from_host(b: PackedByteArray) -> void:
	if my_seat == 0:
		_enter(b)
		return
	if b[0] == Wire.SNAP:
		if game_on:
			snapshot.emit(b)
		return
	var v = Wire.unpack(b)
	match b[0]:
		Wire.ROOM:
			var first := people.is_empty()
			if v is Array and v.size() == 2 and _read_room(v[0], v[1]):
				if first:
					choose({primary = Settings.primary, skin = Shop.worn.skin, title = Shop.worn.title})
				changed.emit()
		Wire.START:
			if v is Dictionary and _plan_ok(v):
				_go = false
				game_on = false
				_held = []
				starting.emit(v)
		Wire.GO:
			_go = true
		Wire.EVENTS:
			if v is Array:
				if game_on:
					events.emit(v)
				elif _held.size() < 2000:
					_held.append(v)
		Wire.STOP:
			_go = true
			stopped.emit()
		Wire.REFUSED:
			close(str(v).left(60))


func _enter(b: PackedByteArray) -> void:
	match b[0]:
		Wire.HELLO:
			if b.size() != 18 or b[1] != Wire.VERSION:
				close("게임 버전이 서로 달라요")
				return
			_nonce = _crypto.generate_random_bytes(16)
			var theirs := b.slice(2)
			set_meta("theirs", theirs)
			_put(1, Wire.auth(_nonce, Wire.proof(_secret, "guest", theirs, _nonce), Settings.nick), true)
		Wire.WELCOME:
			var v = Wire.unpack(b)
			if _nonce.is_empty() or not (v is Array and v.size() == 2 and v[0] is PackedByteArray and v[1] is int) or not _crypto.constant_time_compare(Wire.proof(_secret, "host", _nonce, get_meta("theirs")), v[0]):
				close("이 방은 코드와 맞지 않아 들어가지 않았어요")
				return
			my_seat = v[1]
			_nonce = PackedByteArray()
		Wire.REFUSED:
			var why = Wire.unpack(b)
			close(str(why).left(60) if why is String else "방에 들어가지 못했어요")


static func _rules_ok(r: Dictionary) -> bool:
	return Arena.MAPS.has(r.get("map")) and MatchState.MODES.has(r.get("mode")) and r.get("team_size") in SIZES and r.get("difficulty") in [0, 1, 2]


func _read_room(r, list) -> bool:
	if not (r is Dictionary and list is Array) or not _rules_ok(r) or list.size() > 16:
		return false
	var out := []
	for p in list:
		if not (p is Dictionary and p.get("seat") is int and p.get("name") is String and p.get("team") in [0, 1] and p.get("primary") in WeaponDefs.PRIMARIES and p.get("ready") is bool):
			return false
		if not Shop.ITEMS.has(p.get("skin")) or not Shop.ITEMS.has(p.get("title")):
			return false
		p.name = p.name.left(14)
		out.append(p)
	var first := people.is_empty()
	room = r
	room.playing = bool(r.get("playing", false))
	people = out
	if first:
		joined.emit()
	return true


func _plan_ok(p: Dictionary) -> bool:
	if not _rules_ok(p) or not (p.get("seed") is int) or not (p.get("lineup") is Array) or p.lineup.size() != MatchState.fighters(p.mode, p.team_size):
		return false
	for i in p.lineup.size():
		var e = p.lineup[i]
		if not (e is Dictionary and e.get("name") is String and e.get("seat") is int and e.get("title") is String and e.get("team") == int(i >= p.team_size) and e.get("primary") in WeaponDefs.PRIMARIES and Shop.ITEMS.has(e.get("skin"))):
			return false
		e.name = e.name.left(14)
		e.title = e.title.left(14)
	return p.lineup.any(func(e): return e.seat == my_seat)
