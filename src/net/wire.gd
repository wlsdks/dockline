class_name Wire
extends RefCounted
## Packet formats and room codes. Everything a guest sends has a fixed layout that is
## length-checked before reading; only the host's own packets carry Variants, and those
## can never contain objects.

const VERSION := 5
const PORT := 47615
const PORTS := 4
const CMD_SIZE := 24
const CMD_MAX := 8
const ROW_SIZE := 34
const ALPHABET := "23456789ABCDEFGHJKLMNPQRSTUVWXYZ"
## Private ranges only: a code can never point at an address on the open internet.
const RANGES := [["192.168.0.0", 16], ["10.0.0.0", 8], ["172.16.0.0", 12], ["100.64.0.0", 10], ["127.0.0.0", 8]]

enum { HELLO, AUTH, WELCOME, REFUSED, ROOM, SEAT, START, LOADED, GO, EVENTS, CMDS, SNAP, STOP }


static func _ip_int(ip: String) -> int:
	var p := ip.split(".")
	if p.size() != 4:
		return -1
	var n := 0
	for s in p:
		if not s.is_valid_int() or int(s) < 0 or int(s) > 255:
			return -1
		n = n * 256 + int(s)
	return n


static func range_of(ip: String) -> int:
	var n := _ip_int(ip)
	if n < 0:
		return -1
	for i in RANGES.size():
		var bits: int = 32 - RANGES[i][1]
		if n >> bits == _ip_int(RANGES[i][0]) >> bits:
			return i
	return -1


## 3 bits range, 24 bits address, 2 bits port, 21 bits secret -> ten characters.
static func make_code(ip: String, port: int, secret: int) -> String:
	var r := range_of(ip)
	if r < 0 or port < PORT or port >= PORT + PORTS:
		return ""
	var v := (((r << 24 | (_ip_int(ip) & 0xffffff)) << 2 | (port - PORT)) << 21) | (secret & 0x1fffff)
	var out := ""
	for i in 10:
		out = ALPHABET[v & 31] + out
		v >>= 5
	return out.left(5) + "-" + out.right(5)


## {ip, port, secret}, or empty when the text is not a room code.
static func read_code(text: String) -> Dictionary:
	var t := ""
	for ch in text.left(40).to_upper():
		if ch in " -\t\n":
			continue
		ch = {"0": "O", "1": "I"}.get(ch, ch)
		if not ch in ALPHABET:
			return {}
		t += ch
	if t.length() != 10:
		return {}
	var v := 0
	for ch in t:
		v = v << 5 | ALPHABET.find(ch)
	var r := v >> 47
	if r >= RANGES.size():
		return {}
	var bits: int = 32 - RANGES[r][1]
	var low := (v >> 23) & 0xffffff
	var n := (_ip_int(RANGES[r][0]) >> bits << bits) | (low & ((1 << bits) - 1))
	var ip := "%d.%d.%d.%d" % [n >> 24 & 255, n >> 16 & 255, n >> 8 & 255, n & 255]
	return {ip = ip, port = PORT + (v >> 21 & 3), secret = v & 0x1fffff}


static func proof(secret: int, side: String, a: PackedByteArray, b: PackedByteArray) -> PackedByteArray:
	return Crypto.new().hmac_digest(HashingContext.HASH_SHA256, ("room %d" % secret).to_utf8_buffer(), side.to_utf8_buffer() + a + b)


static func pack(type: int, body = null) -> PackedByteArray:
	return PackedByteArray([type]) + var_to_bytes(body)


## Only used by guests, on what the host sent. Objects are refused by the decoder.
static func unpack(b: PackedByteArray) -> Variant:
	return bytes_to_var(b.slice(1))


# ---- guest -> host, fixed layouts

static func auth(nonce: PackedByteArray, mac: PackedByteArray, name: String) -> PackedByteArray:
	return PackedByteArray([AUTH, VERSION]) + nonce + mac + name.to_utf8_buffer()


static func read_auth(b: PackedByteArray) -> Dictionary:
	if b.size() < 50 or b.size() > 50 + 64 or b[1] != VERSION:
		return {}
	return {nonce = b.slice(2, 18), mac = b.slice(18, 50), name = Settings.clean_name(b.slice(50).get_string_from_utf8())}


static func seat(team: int, ready: bool, primary: String, skin: String, title: String) -> PackedByteArray:
	return PackedByteArray([SEAT, team, int(ready), maxi(0, WeaponDefs.PRIMARIES.find(primary)), Shop.index(skin), Shop.index(title)])


static func read_seat(b: PackedByteArray) -> Dictionary:
	if b.size() != 6:
		return {}
	return {team = b[1] & 1, ready = b[2] == 1, primary = WeaponDefs.PRIMARIES[mini(b[3], WeaponDefs.PRIMARIES.size() - 1)], skin = Shop.at(b[4], "skin"), title = Shop.at(b[5], "title")}


static func cmds(list: Array) -> PackedByteArray:
	var s := StreamPeerBuffer.new()
	s.put_u8(CMDS)
	s.put_u8(list.size())
	for e in list:
		s.put_data(e)
	return s.data_array


static func cmd(c: UserCmd, life: int, seen: float) -> PackedByteArray:
	var s := StreamPeerBuffer.new()
	s.put_u32(c.seq)
	s.put_u8(life)
	s.put_8(roundi(clampf(c.move.x, -1, 1) * 127))
	s.put_8(roundi(clampf(c.move.y, -1, 1) * 127))
	s.put_u8(int(c.jump) | int(c.crouch) << 1 | int(c.walk) << 2 | int(c.fire) << 3 | int(c.aim) << 4 | int(c.reload) << 5 | int(c.use) << 6)
	s.put_float(c.yaw)
	s.put_float(c.pitch)
	s.put_half(c.absorb)
	s.put_8(c.slot)
	s.put_u8(c.build)
	s.put_float(seen)
	return s.data_array


## [UserCmd, life, seen], or empty if any number is not finite.
static func read_cmd(b: PackedByteArray, at: int) -> Array:
	var c := UserCmd.new()
	c.seq = b.decode_u32(at)
	c.move = Vector2(b.decode_s8(at + 5), b.decode_s8(at + 6)) / 127.0
	var f := b[at + 7]
	c.jump = f & 1
	c.crouch = f & 2
	c.walk = f & 4
	c.fire = f & 8
	c.aim = f & 16
	c.reload = f & 32
	c.use = f & 64
	c.yaw = b.decode_float(at + 8)
	c.pitch = b.decode_float(at + 12)
	c.absorb = b.decode_half(at + 16)
	c.slot = b.decode_s8(at + 18)
	c.build = mini(b[at + 19], Build.KINDS.size() - 1)
	var seen := b.decode_float(at + 20)
	if not (is_finite(c.yaw) and is_finite(c.pitch) and is_finite(c.absorb) and is_finite(seen)) or absf(c.yaw) > 10.0:
		return []
	return [c, b[at + 4], seen]


static func read_cmds(b: PackedByteArray) -> Array:
	if b.size() < 2 or b[1] > CMD_MAX or b.size() != 2 + b[1] * CMD_SIZE:
		return []
	var out := []
	for i in b[1]:
		var e := read_cmd(b, 2 + i * CMD_SIZE)
		if e.is_empty():
			return []
		out.append(e)
	return out


# ---- host -> guest, thirty times a second

static func snap(game: Game) -> PackedByteArray:
	var s := StreamPeerBuffer.new()
	var st := game.state
	s.put_u32(game.ticks)
	s.put_u8(st.phase)
	s.put_float(st.clock)
	s.put_u8(st.scores[0])
	s.put_u8(st.scores[1])
	s.put_u8(st.round_no)
	s.put_u8(st.attackers)
	s.put_u8(int(st.bomb_planted))
	s.put_float(st.fuse)
	s.put_u8(clampi(game.parts, 0, 255))
	s.put_u8(game.combatants.size())
	for c in game.combatants:
		var w := c.weapon()
		s.put_u8(c.life)
		s.put_u8(int(c.alive) | int(c.grounded()) << 1 | int(c.scoped) << 2 | int(c.busy) << 3 | int(c.task == "defuse") << 4 | int(c.throw_t >= 0.0) << 5 | int(c.protect_left > 0.0) << 6 | int(c.task == "revive") << 7)
		s.put_float(c.global_position.x)
		s.put_float(c.global_position.y)
		s.put_float(c.global_position.z)
		s.put_half(c.velocity.x)
		s.put_half(c.velocity.y)
		s.put_half(c.velocity.z)
		s.put_half(c.yaw)
		s.put_half(c.pitch)
		s.put_u8(ceili(clampf(c.hp, 0, 100)))
		s.put_u8(roundi(c.crouch_amount * 255))
		s.put_u8(c.current)
		s.put_u8(w.ammo)
		s.put_u8(w.reserve)
		s.put_u8(ceili(clampf(w.reload_left / maxf(0.01, w.def.get("reload", 1.0)), 0, 1) * 255))
		s.put_u8(roundi(clampf(c.draw_left / w.def.draw, 0, 1) * 255))
		s.put_u8(roundi(clampf(c.throw_t, 0, 5) * 50))
		s.put_u8(roundi(clampf(c.task_t, 0, 1) * 255))
		s.put_u8(c.stunt)
	return s.data_array


const SNAP_HEAD := 20


## b = [SNAP, u32 ack, snap()...]
static func read_snap(b: PackedByteArray, count: int) -> Dictionary:
	if b.size() != 5 + SNAP_HEAD + count * ROW_SIZE or b[5 + SNAP_HEAD - 1] != count:
		return {}
	var out := {ack = b.decode_u32(1), tick = b.decode_u32(5), phase = mini(b[9], 3), clock = b.decode_float(10), s0 = b[14], s1 = b[15], round = b[16], attackers = b[17] & 1, planted = b[18] == 1, fuse = b.decode_float(19), parts = b[23], rows = []}
	for i in count:
		var a := 5 + SNAP_HEAD + i * ROW_SIZE
		var r := {life = b[a], flags = b[a + 1], pos = Vector3(b.decode_float(a + 2), b.decode_float(a + 6), b.decode_float(a + 10)),
			vel = Vector3(b.decode_half(a + 14), b.decode_half(a + 16), b.decode_half(a + 18)), yaw = b.decode_half(a + 20), pitch = b.decode_half(a + 22),
			hp = b[a + 24], crouch = b[a + 25] / 255.0, cur = b[a + 26], ammo = b[a + 27], reserve = b[a + 28],
			reload = b[a + 29] / 255.0, draw = b[a + 30] / 255.0, throw = b[a + 31] / 50.0, task = b[a + 32] / 255.0, stunt = mini(b[a + 33], Combatant.Stunt.SLAM)}
		if not (r.pos.is_finite() and r.vel.is_finite() and is_finite(r.yaw) and is_finite(r.pitch)):
			return {}
		out.rows.append(r)
	return out
