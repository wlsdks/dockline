extends SceneTree
## Two real copies of the game playing each other over the loopback address.
## tests/net.sh starts them: -- host|guest DIR LAG_MS LOSS
## Real time on purpose: both sides must keep the same pace.

class Pilot:  ## plays for the person at the keyboard
	var brain: BotBrain
	var game: Game
	var c: Combatant
	var input: PlayerInput
	func make_cmd(dt: float) -> UserCmd:
		var k := input.make_cmd(dt)
		if input.build and c.alive:
			k.fire = c.time - floorf(c.time) < 0.5  # keeps trying until there is room
			k.move = Vector2(0, 0.5)
			k.yaw = c.yaw + dt
			return k
		return brain.make_cmd(dt) if c.alive else k
	func on_spawn(who: Combatant) -> void:
		input.on_spawn(who)

var main: Main
var net: Net
var host := false
var dir := ""
var fails := 0
var checks := 0
var flesh := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	print("  ok    " if cond else "  FAIL  ", what)
	fails += int(not cond)


func until(f: Callable, secs: float) -> bool:
	var t := Time.get_ticks_msec()
	while not f.call():
		if Time.get_ticks_msec() - t > secs * 1000:
			return false
		await process_frame
	return true


func put(name: String, v) -> void:
	var f := FileAccess.open(dir + "/" + name + ".part", FileAccess.WRITE)
	f.store_var(v)
	f.close()
	DirAccess.rename_absolute(dir + "/" + name + ".part", dir + "/" + name)


func take(name: String, secs := 60.0):
	if not await until(func(): return FileAccess.file_exists(dir + "/" + name), secs):
		return null
	return FileAccess.open(dir + "/" + name, FileAccess.READ).get_var()


func pilot(sd: int) -> void:
	var p := Pilot.new()
	p.game = main.game
	p.c = main.game.human
	p.input = main.input
	p.brain = BotBrain.new(p.c, main.game, 2, sd)
	main.game.controllers[p.c] = p


func table() -> Array:
	return main.game.combatants.map(func(c): return [c.display_name, c.team, c.kills, c.deaths, c.assists, c.headshots, c.shots_hit])


func live() -> bool:
	return main.game != null and not main.game.paused and not main._loading


func _initialize() -> void:
	run()


func run() -> void:
	var a := OS.get_cmdline_user_args()
	host = a[0] == "host"
	dir = a[1]
	Settings.persist = false
	Settings.nick = "방장" if host else "친구"
	Settings.primary = "rifle" if host else "smg"
	Engine.max_fps = 60
	main = load("res://scenes/main.tscn").instantiate()
	main.min_load = false
	main.input.only_device = 77
	root.add_child(main)
	net = main.net
	await process_frame
	if "zombie" in a:
		if host:
			await horde_host(int(a[2]), float(a[3]))
		else:
			await horde_guest(int(a[2]), float(a[3]))
	elif host:
		await as_host(int(a[2]), float(a[3]))
	else:
		await as_guest(int(a[2]), float(a[3]))
	print("%d checks, %d failed" % [checks, fails])
	quit(1 if fails else 0)


## Zombie mode with a friend: one squad, the same infected on both screens, one of the two
## falls and comes back after the wave, and both win together.
func horde_host(lag: int, loss: float) -> void:
	main.menu.host_pressed.emit("127.0.0.1")
	await until(func(): return main.room_ui != null, 10)
	net.set_rule("team_size", 1)
	put("code", net.code)
	ok(await until(func(): return net.people.size() == 2, 30), "a friend gets in")
	net.set_rule("mode", "zombie")
	ok(net.room.team_size == 2 and net.people.all(func(p): return p.team == 0), "switching to zombie mode puts everyone in one squad that fits")
	net.set_rule("team_size", 1)
	ok(net.room.team_size == 2, "the squad cannot shrink below the people in it")
	net.set_rule("team_size", 3)
	ok(await until(func(): return net.can_start(), 10), "friend gets ready")
	net.lag_ms = lag
	net.loss = loss
	net.start_match(21)
	ok(await until(live, 30), "match starts")
	pilot(1)
	var g := main.game
	ok(g.combatants.size() == 3 + MatchState.HORDE, "three survivors and the horde")
	var guest: Combatant = g.combatants.filter(func(c): return c.seat > 1)[0]
	ok(await until(func(): return g.state.is_live() and g.state.scores[1] < 10, 50), "the first wave is being fought")
	guest.take_damage(500, g.combatants[-1], "z_walker", "body")
	ok(await until(func(): return g.state.scores[0] == 1, 80), "the first wave is cleared")
	await create_timer(0.3).timeout
	ok(guest.alive, "the friend is back (helped up %d times)" % g.combatants.slice(0, 3).reduce(func(n, c): return n + c.defuses, 0))
	ok(await until(func(): return g.state.round_no == 2 and g.state.is_live() and g.alive_counts()[1] >= 3, 30), "the second wave comes")
	put("where", g.combatants.map(func(c): return [c.alive, c.primary, c.display_name]))
	g.parts = 6
	for c in g.combatants:
		c.protect_left = maxf(c.protect_left, 25.0) if not c.beast else 0.0
	var mark := g._build_id
	ok(await until(func(): return g._build_id > mark, 25), "the friend puts up a barricade")
	await create_timer(0.6).timeout
	put("builds", [g.builds.map(func(b): return [b.id, b.kind]), g.parts])
	await create_timer(2.0).timeout
	var big: Combatant = g.combatants[-1]
	big.tough = 400.0
	g._spawn(big, g._den(), 0.0)
	ok(await until(func(): return big.stunt == Combatant.Stunt.NONE, 10), "the crusher roars first")
	big.global_position = guest.global_position + Vector3(3, 0.05, 0)
	guest.protect_left = 0.0
	guest.hp = 100.0
	guest.tough = 50.0
	g.slam(big)
	ok(await until(func(): return big.stunt == Combatant.Stunt.RUSH, 40), "it charges")
	await create_timer(1.0).timeout
	g.state.scores[1] += 1
	big.tough = 1.0
	big.take_damage(5000, guest, "smg", "head")
	ok(g.state.bosses == 1, "the crusher is down")
	await create_timer(1.0).timeout
	g.state.round_no = MatchState.WAVES
	for c in g.combatants:
		if c.beast and c.alive:
			g.state.scores[1] = 1
			c.take_damage(5000, guest, "smg", "head")
			break
	ok(g.state.phase == MatchState.Phase.OVER and g.state.winner == 0, "clearing the last wave wins")
	put("host_table", [table().slice(0, 3), g.state.scores])
	ok(await until(func(): return main.results != null, 10), "result screen appears")
	await take("done", 20)
	main.leave_room() if main.room_ui else main.leave()


func horde_guest(lag: int, loss: float) -> void:
	main.menu.join_pressed.emit(await take("code"))
	ok(await until(func(): return main.room_ui != null, 12), "in the waiting room")
	await until(func(): return net.room.mode == "zombie" and net.room.team_size == 3, 10)
	net.choose({team = 1, ready = true})
	await create_timer(0.4).timeout
	ok(net.me().team == 0, "nobody can sit with the infected")
	net.lag_ms = lag
	net.loss = loss
	ok(await until(live, 40), "match starts")
	var g: NetGame = main.game
	pilot(3)
	var jumps := [0, 0]
	var before := {}
	var watch := func():
		for c in g.combatants:
			if c.beast and c.alive and before.has(c) and before[c][1] == c.life:
				jumps[1] += 1
				jumps[0] += int(c.global_position.distance_to(before[c][0]) > 0.16)
			before[c] = [c.global_position, c.life]
	physics_frame.connect(watch)
	ok(await until(func(): return not g.human.alive, 60), "the friend falls")
	ok(await until(func(): return g.state.scores[0] == 1 and g.human.alive and g.state.phase == MatchState.Phase.ROUND_END, 90), "and returns when the wave is over")
	ok(g.human.hp == 100 and g.human.weapons[0].reserve == g.human.weapons[0].def.reserve, "healthy and with full pouches")
	var there = await take("where", 40)
	main.input.build = 1
	var theirs2 = await take("builds", 40)
	main.input.build = 0
	ok(theirs2 != null and theirs2[0].size() > 0 and g.builds.map(func(b): return [b.id, b.kind]) == theirs2[0], "the same builds stand on both screens %s" % [theirs2])
	await create_timer(0.4).timeout
	var saw := {}
	var watch_boss := func():
		if is_instance_valid(g) and g.boss():
			saw[g.boss().stunt] = true
	physics_frame.connect(watch_boss)
	var rings := [0]
	g.shock.connect(func(_p): rings[0] += 1)
	var same := 0
	for i in there.size():
		same += int(g.combatants[i].primary == there[i][1] and (not there[i][0] or g.combatants[i].display_name == there[i][2]))
	ok(same >= there.size() - 1, "both see the same kinds of infected (%d of %d)" % [same, there.size()])
	ok(await until(func(): return g.state.phase == MatchState.Phase.OVER, 30) and g.state.winner == 0, "the win arrives")
	physics_frame.disconnect(watch)
	physics_frame.disconnect(watch_boss)
	ok(saw.has(Combatant.Stunt.ROAR) and saw.has(Combatant.Stunt.WIND) and saw.has(Combatant.Stunt.RUSH) and rings[0] > 0 and g.state.bosses == 1, "every move of the crusher is seen here too %s" % [saw.keys()])
	var theirs = await take("host_table", 10)
	ok(theirs[0] == table().slice(0, 3) and theirs[1] == g.state.scores, "same table and waves on both screens %s" % [theirs[1]])
	print("   infected: %d of %d steps uneven; own soldier: %d corrections, worst %.2f m, in %d ticks" % [jumps[0], jumps[1], g.fixes, g.worst, g.ticks])
	ok(jumps[1] > 1000 and jumps[0] < jumps[1] / 50 and g.fixes < g.ticks / 8, "they move smoothly")
	ok(await until(func(): return main.results != null, 10) and Career.data.best_wave == g_waves(theirs), "result screen and record")
	put("done", true)
	main.leave()


func g_waves(theirs: Array) -> int:
	return theirs[1][0]


func as_host(lag: int, loss: float) -> void:
	main.menu.host_pressed.emit("127.0.0.1")
	ok(await until(func(): return main.room_ui != null, 10), "opening a room shows the waiting room")
	ok(Wire.read_code(net.code).get("ip") == "127.0.0.1", "room code leads back to this computer")
	net.set_rule("team_size", 3)
	net.set_rule("map", "station")
	ok(not net.can_start(), "cannot start alone")
	put("code", net.code)
	ok(await until(func(): return net.people.size() == 2, 30), "a friend with the code gets in")
	ok(net._bans.size() == 1, "the wrong code was refused and remembered")
	ok(net.people.size() == 2 and net.people[1].name == "친구" and net.people[1].team == 1, "friend is seated on the emptier side")
	ok(not net.can_start(), "waits until everyone is ready")
	ok(await until(func(): return net.can_start(), 10), "friend gets ready")
	net.lag_ms = lag
	net.loss = loss
	seed(5)
	net.start_match(11)
	ok(await until(live, 30), "match starts")
	pilot(1)
	main.game.state.kill_target = 14
	var g := main.game
	var guest: Combatant = g.combatants.filter(func(c): return c.seat > 1)[0]
	# every shot of the guest by its number: who was hit, and who could not be hurt then
	var fired := {}
	var struck := [[]]
	g.hurt.connect(func(v, a, _d, _z): if a == guest: struck[0].append(g.combatants.find(v)))
	g.shot.connect(func(c, _a, _b, _n, _s):
		if c == guest:
			var s: NetSeat = net.relay.seats[guest.seat]
			var out := range(g.combatants.size()).filter(func(i): return not g.combatants[i].alive or g.combatants[i].protect_left > 0.0)
			struck[0] = []  # the damage follows the shot
			fired[s.done] = [struck[0], out])
	ok(await until(func(): return g.state.phase == MatchState.Phase.OVER, 100), "match is decided")
	put("shots", fired)
	put("host_table", [table(), g.state.scores, guest.shots_hit, guest.shots_fired, guest.damage_done])
	var b: Array = net.relay.seats[guest.seat].behind
	b.sort()
	print("   shots judged against a picture %.0f ticks old, at most %.0f" % [b[b.size() / 2], b[-1]])
	ok(await until(func(): return main.results != null, 10), "result screen appears")
	main.results.again.emit()
	ok(main.room_ui != null and not net.room.playing and net.people.size() == 2, "everyone is back in the same room")
	# second match: the friend leaves half way
	net.set_rule("mode", "bomb")
	ok(await until(func(): return net.can_start(), 20), "ready again for the next match")
	net.start_match(12)
	ok(await until(live, 30), "second match starts")
	guest = main.game.combatants.filter(func(c): return c.seat > 1)[0]
	pilot(2)
	ok(await until(func(): return net.people.size() == 1, 40), "host notices the friend leaving")
	await create_timer(0.3).timeout
	ok(guest.seat == 0 and main.game.controllers[guest] is BotBrain, "a bot takes over the empty seat")
	main.leave()
	ok(main.room_ui != null and net.is_host() and main.game == null, "ending the match keeps the room open")
	# the friend comes back only to send nonsense
	net.lag_ms = 0
	net.loss = 0.0
	ok(await until(func(): return net.people.size() == 2, 30), "friend can return")
	put("back", true)
	ok(await until(func(): return net.people.size() == 1, 30), "a flood of nonsense gets a guest removed")
	ok(net.is_host() and main.room_ui != null, "the room survives it")
	ok(await take("locked", 30) == true, "guessing codes gets an address locked out")
	main.leave_room()
	ok(not net.active() and main.menu.visible, "closing the room returns to the menu")


func as_guest(lag: int, loss: float) -> void:
	var code = await take("code")
	var real := Wire.read_code(code)
	main.menu.join_pressed.emit("ABC")
	ok(not net.active() and main.menu.note != "", "a malformed code is explained")
	main.menu.join_pressed.emit(Wire.make_code(real.ip, real.port, real.secret ^ 5))
	ok(await until(func(): return not net.active(), 12) and "코드" in main.menu.note, "wrong code: " + main.menu.note)
	main.menu.join_pressed.emit(code)
	ok(await until(func(): return main.room_ui != null, 12), "right code opens the waiting room")
	ok(net.room.map == "station" and net.room.team_size == 3, "host's rules are shown")
	await create_timer(0.5).timeout
	ok(net.me().primary == "smg", "own weapon choice reached the room")
	net.choose({ready = true})
	ok(await until(func(): return main.game != null, 20), "host starts the match")
	net.lag_ms = lag
	net.loss = loss
	ok(await until(live, 30), "match starts")
	var g: NetGame = main.game
	ok(g.human.display_name == "친구" and g.human.team == 1 and g.arena.id == "station", "plays the seat from the room, on the host's map")
	pilot(3)
	var moved := [0.0, 0.0, 0]
	var before := {}
	var seen := {}
	var through := [false]  # most bullets go on through the body
	var near := func(p: Vector3) -> int:
		var best := 0
		for i in g.combatants.size():
			if g.combatants[i] != g.human and g.combatants[i].chest_pos().distance_to(p) < g.combatants[best].chest_pos().distance_to(p):
				best = i
		return best
	var who := [0]
	g.pierced.connect(func(c, p, _n, s):
		if c == g.human and s == "flesh" and not through[0]:
			through[0] = true
			who[0] = near.call(p))
	g.shot.connect(func(c, _a, b, _n, s):
		if c == g.human and c.weapon().def.kind == "gun":
			if s == "flesh" or through[0]:
				flesh += 1
				seen[g._seq] = who[0] if through[0] else near.call(b)
			through[0] = false)
	var jumps := [0]
	var watch := func():
		for c in g.combatants:
			if c != g.human and c.alive and before.has(c) and before[c][1] == c.life:
				var d: float = c.global_position.distance_to(before[c][0])
				moved[0] += d
				moved[1] = maxf(moved[1], d)
				moved[2] += 1
				jumps[0] += int(d > 0.16)
			before[c] = [c.global_position, c.life]
	physics_frame.connect(watch)
	ok(await until(func(): return g.state.phase == MatchState.Phase.OVER, 100), "match is decided")
	physics_frame.disconnect(watch)
	var mine := [table(), g.state.scores.duplicate()]
	var theirs = await take("host_table", 10)
	ok(theirs != null and theirs[0] == mine[0] and theirs[1] == mine[1], "both screens show the same scores and table %s" % [mine[1]])
	if theirs and theirs[0] != mine[0]:
		print(theirs[0], "\n", mine[0])
	print("   own soldier: %d corrections, worst %.2f m, in %d ticks" % [g.fixes, g.worst, g.ticks])
	print("   others: moved %.0f m, largest step %.2f m, %d of %d steps uneven" % [moved[0], moved[1], jumps[0], moved[2]])
	print("   guest fired %d, saw %d hits, host counted %d, damage %d" % [theirs[3], flesh, theirs[2], theirs[4]])
	ok(moved[0] > 50.0 and moved[1] < 0.6, "others move smoothly")
	ok(g.fixes < g.ticks / 10 and g.worst < 1.5, "prediction agrees with the host")
	var fired: Dictionary = await take("shots", 10)
	var lost := 0  # hits seen here that did nothing, although the target could be hurt
	for q in seen:
		var f = fired.get(q)
		if f and not seen[q] in f[0] and not seen[q] in f[1]:
			lost += 1
	print("   hits without a reason to fail: %d of %d" % [lost, seen.size()])
	ok(theirs[3] > 20 and lost <= maxi(2, seen.size() / 8), "what looks like a hit is a hit")
	ok(await until(func(): return main.results != null, 10), "result screen appears")
	var had := Shop.coins
	ok(had > Shop.START_COINS, "points were earned (%d)" % had)
	main.results.again.emit()
	ok(main.room_ui != null, "back in the room")
	await until(func(): return not net.room.playing and net.room.mode == "bomb", 20)
	net.choose({ready = true})
	ok(await until(live, 40), "second match starts")
	pilot(4)
	await create_timer(6.0).timeout
	ok(main.game.state.is_live() and main.game.state.mode == "bomb", "bomb round runs on the guest")
	net.lag_ms = 0
	net.loss = 0.0
	main.leave()
	ok(not net.active() and main.menu.visible, "leaving goes to the menu")
	await create_timer(2.5).timeout
	main.menu.join_pressed.emit(code)
	ok(await until(func(): return main.room_ui != null, 20), "can come back")
	await take("back", 10)
	var r := RandomNumberGenerator.new()
	r.seed = 1
	for i in 1500:
		if not net.active():
			break
		var b := PackedByteArray()
		b.resize(r.randi_range(1, 400))
		for k in b.size():
			b[k] = r.randi() & 255
		b[0] = r.randi_range(0, 14)
		net._put_now(1, b, true)
		if i % 25 == 0:
			await process_frame
	ok(await until(func(): return not net.active(), 15), "host cuts the flood off: " + main.menu.note)
	for i in 5:
		net.join(Wire.make_code(real.ip, real.port, real.secret ^ (i + 9)))
		await until(func(): return not net.active(), 12)
	net.join(code)
	await until(func(): return not net.active() or net.my_seat > 0, 12)
	put("locked", net.my_seat == 0)
	ok(net.my_seat == 0, "after five wrong codes even the right one has to wait")
