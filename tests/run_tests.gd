extends SceneTree
## Run everything in parallel with tests/run_all.sh, or one part with
## godot --headless --path . --fixed-fps 60 --script tests/run_tests.gd -- <unit|world[:MAP]|tdm:SEED[:LEVEL[:MAP]]|bomb:SEED[:LEVEL[:MAP]]>

var fails := 0
var checks := 0


func ok(cond: bool, what: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		printerr("  FAIL: ", what)


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	for part in OS.get_cmdline_user_args():
		if part == "unit":
			_weapons()
			_rules()
			_gait()
			_arms()
			_shop()
			_wire()
			await _builds()
		elif part.begins_with("world"):
			await _world(part.get_slice(":", 1) if ":" in part else "dock")
		else:
			var f := part.split(":")
			Settings.map = f[3] if f.size() > 3 else "dock"
			await _sim(f[0], int(f[1]), int(f[2]) if f.size() > 2 else 1)
	ok(checks > 0, "no test part given")
	print("%d checks, %d failed" % [checks, fails])
	quit(1 if fails else 0)


func _weapons() -> void:
	print("[weapons]")
	var w := WeaponState.new("rifle")
	ok(w.fire(), "first shot fires")
	ok(not w.fire(), "fire rate is limited")
	for i in 400:
		w.tick(1.0 / 60)
		w.fire()
	ok(w.ammo == 0 and not w.can_fire(), "magazine empties")
	ok(w.start_reload(), "reload starts")
	ok(not w.can_fire(), "no firing while reloading")
	for i in 200:
		w.tick(1.0 / 60)
	ok(w.ammo == 30 and w.reserve == 60, "reload moves 30 rounds")
	ok(not w.start_reload(), "full magazine does not reload")
	w.reserve = 5
	w.ammo = 0
	w.start_reload()
	for i in 200:
		w.tick(1.0 / 60)
	ok(w.ammo == 5 and w.reserve == 0, "partial reload")
	var r := WeaponDefs.get_def("rifle")
	ok(WeaponDefs.damage_at(r, "head", 10) >= 100, "rifle headshot kills")
	ok(WeaponDefs.damage_at(r, "body", 10) < 50, "rifle body shot does not two-tap")
	ok(WeaponDefs.damage_at(r, "body", 60) < WeaponDefs.damage_at(r, "body", 5), "falloff")
	var s := WeaponDefs.get_def("sniper")
	ok(WeaponDefs.damage_at(s, "body", 50) >= 100 and WeaponDefs.damage_at(s, "legs", 50) < 100, "sniper body kills, legs do not")
	var sw := WeaponState.new("sniper")
	ok(w.spread_deg(1, true, false, false) < w.spread_deg(1, false, false, false) + 0.01, "jump shot is no worse than run shot")
	ok(w.spread_deg(0, false, false, false) < w.spread_deg(0, true, false, false), "standing beats jumping")
	ok(sw.spread_deg(0, false, false, true) < 0.1 and sw.spread_deg(0, false, false, false) > 2.0, "scope matters")
	var sg := WeaponState.new("shotgun")
	sg.ammo = 3
	ok(sg.start_reload(), "shotgun starts feeding")
	for i in 40:
		sg.tick(1.0 / 60)
	ok(sg.ammo == 4 and sg.reload_left > 0.0, "shells go in one at a time")
	ok(sg.fire() and sg.ammo == 3 and sg.reload_left == 0.0, "a shot interrupts the feeding")
	ok(sg.start_reload(), "feeding resumes")
	for i in 300:
		sg.tick(1.0 / 60)
	ok(sg.ammo == 6 and sg.reload_left == 0.0 and sg.reserve == 26, "feeding stops when full (%d, %d left)" % [sg.ammo, sg.reserve])
	ok(WeaponDefs.loadout("bogus")[0] == "rifle", "invalid loadout falls back")


func _gait() -> void:
	print("[gait]")
	for v in [2.0, 2.9, 4.5, 5.8, 6.8]:
		var s := Motion.stride(v, 0.0)
		var dp: float = 0.001
		var worst := 0.0
		var jump := 0.0
		for i in 1000:
			var a := Motion.foot(i * dp, s)
			var b := Motion.foot(fmod((i + 1) * dp, 1.0), s)
			jump = maxf(jump, a.distance_to(b))
			if (i + 1) * dp < s.duty:
				var ground: float = (b.x - a.x) / (dp * s.length / v)
				worst = maxf(worst, absf(ground + v))
		ok(worst < 0.01, "planted foot does not skate at %.1f m/s (%.3f)" % [v, worst])
		ok(jump < 0.03, "foot path has no jumps at %.1f m/s (%.3f)" % [v, jump])


## Whatever a soldier does, each hand must stay on the end of its forearm.
func _arms() -> void:
	var c := Combatant.new()
	root.add_child(c)
	c.spawn(Vector3.ZERO, 0, 0)
	c.draw_left = 0
	var m := SoldierModel.new()
	c.add_child(m)
	m.setup(c, false)
	m.demo = true
	m.set_process(false)
	var worst := 0.0
	var where := ""
	var bends := {}
	for id in ["rifle", "smg", "shotgun", "sniper", "pistol", "knife", "grenade"]:
		if id in WeaponDefs.PRIMARIES:
			c.primary = id
			c.spawn(Vector3.ZERO, 0, 0)
			c.draw_left = 0
		c.current = {"pistol": 1, "knife": 2, "grenade": 3}.get(id, 0)
		m._process(0.001)
		for pitch in [-1.4, -0.6, 0.0, 0.7, 1.4]:
			for v in [Vector3.ZERO, Vector3(0, 0, -5.8), Vector3(5, 0, 0), Vector3(0, 0, 4)]:
				for cr in [0.0, 1.0]:
					c.pitch = pitch
					c.velocity = v
					c.crouch_amount = cr
					for k in 30:
						m._pose(1.0 / 60, 0)
					for k in 24:
						var u := k / 23.0
						var w := c.weapon()
						m._swing_t = u * 0.6
						m._shot_t = u * 1.1
						c.throw_t = u * 0.6 if id == "grenade" and k % 2 == 0 else -1.0
						m._throw_t = u * 0.7
						w.reload_left = (1.0 - u) * float(w.def.reload) if w.def.kind == "gun" and k % 4 > 0 else 0.0
						c.busy = k == 7 or k == 19
						c.task = "plant" if k == 7 else "defuse"
						c.task_t = u
						m._pose(0.0001, 0)
						var g := m.arm_gap()
						var wb := m.wrist_bend()
						var tag: String = c.task if c.busy else ("%s reload" % id if w.reload_left > 0.0 else ("throw" if id == "grenade" else id))
						var b0: Vector2 = bends.get(tag, Vector2.ZERO)
						bends[tag] = Vector2(maxf(b0.x, wb.x), maxf(b0.y, wb.y))
						if g > worst:
							worst = g
							where = "%s pitch %.1f speed %s crouch %d frame %d" % [id, pitch, v, cr, k]
					c.busy = false
	ok(worst < 0.01, "hands never part from the arms (%.1f mm, %s)" % [worst * 1000.0, where])
	var most := 0.0
	for tag in bends:
		most = maxf(most, rad_to_deg(maxf(bends[tag].x, bends[tag].y)))
	ok(most < 80.0, "wrists stay within what a wrist can do (%.0f deg)" % most)
	for tag in bends:
		print("  wrist bend, degrees right/left  %s %.0f / %.0f" % [tag, rad_to_deg(bends[tag].x), rad_to_deg(bends[tag].y)])
	c.free()


func _rules() -> void:
	print("[rules]")
	var m := MatchState.new("tdm")
	m.on_kill(0, 1)
	ok(m.scores == [0, 0], "no score during freeze")
	m.tick(4, [5, 5])
	ok(m.is_live(), "goes live")
	m.on_kill(0, 1)
	m.on_kill(1, 1)
	ok(m.scores == [2, 0], "kill and suicide both credit the opponent")
	m.kill_target = 3
	m.on_kill(0, 1)
	ok(m.phase == MatchState.Phase.OVER and m.winner == 0, "kill target ends match")
	var d := MatchState.new("tdm")
	d.tick(4, [1, 1])
	d.tick(999, [1, 1])
	ok(d.phase == MatchState.Phase.OVER and d.winner == -1, "time out draw")
	var b := MatchState.new("bomb")
	ok(not b.plant(0, Vector3.ZERO, "A"), "no plant in freeze")
	b.tick(4, [5, 5])
	ok(not b.plant(1, Vector3.ZERO, "A"), "defenders cannot plant")
	ok(b.plant(0, Vector3.ONE, "A") and not b.plant(0, Vector3.ONE, "A"), "plants once")
	b.tick(1, [0, 3])
	ok(b.is_live(), "planted bomb outlives attackers")
	ok(not b.defuse(0) and b.defuse(1), "only defenders defuse")
	ok(b.scores == [0, 1] and not b.bomb_planted, "defuse wins round")
	b.tick(5, [0, 3])
	ok(b.round_no == 2 and b.phase == MatchState.Phase.FREEZE, "next round")
	b.tick(4, [5, 5])
	b.plant(0, Vector3.ONE, "B")
	b.tick(36, [5, 5])
	ok(b.scores == [1, 1], "explosion wins round")
	b.tick(5, [5, 5])
	b.tick(4, [5, 5])
	b.tick(101, [5, 5])
	ok(b.scores == [1, 2], "time out favours defenders")
	for i in 20:
		b.tick(5, [5, 5])
		b.tick(4, [5, 5])
		b.tick(1, [5, 0] if b.attackers == 0 else [0, 5])
	ok(b.phase == MatchState.Phase.OVER and maxi(b.scores[0], b.scores[1]) == 5, "match ends at 5 rounds")
	ok(b.attackers == 1 and b.side_of(1) == 0, "sides swap")


func _world(map := "dock") -> void:
	print("[world %s]" % map)
	Settings.map = map
	var g := Game.new()
	root.add_child(g)
	g.setup("tdm", 5, 1, null, 5)
	g.paused = true
	while not g.nav_ready():
		await physics_frame
	var starts := g.arena.spawn_points(0) + g.arena.spawn_points(1)
	var goals: Array = g.arena.patrol + g.arena.sites.values()
	var bad := 0
	for s in starts:
		for p in goals:
			var path := g.find_path(s.origin, p)
			if path.is_empty() or path[-1].distance_to(p) > 1.0:
				bad += 1
				printerr("   unreachable ", s.origin, " -> ", p, " got ", path[-1] if path.size() else null)
	ok(bad == 0, "every goal is reachable from every spawn (%d bad)" % bad)
	var space := g.get_world_3d().direct_space_state
	var cap := CapsuleShape3D.new()
	cap.radius = Combatant.RADIUS
	cap.height = 1.7
	for s in starts:
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = cap
		q.collision_mask = Combatant.LAYER_WORLD
		q.transform.origin = s.origin + Vector3.UP * 0.95
		ok(space.intersect_shape(q).is_empty(), "spawn is clear %s" % s.origin)
	var los := 0
	for a in g.arena.spawn_points(0):
		for b in g.arena.spawn_points(1):
			var q := PhysicsRayQueryParameters3D.create(a.origin + Vector3.UP * 1.6, b.origin + Vector3.UP * 1.6, 1)
			if space.intersect_ray(q).is_empty():
				los += 1
	ok(los == 0, "no spawn-to-spawn sight line (%d)" % los)
	if map != "dock":
		g.free()
		return
	# hitboxes: aim a real shot at each zone
	var a := g.combatants[0]
	var v := g.combatants[5]
	a.primary = "sniper"
	for zone in [["head", 1.64, 0.0], ["body", 1.15, 0.0], ["legs", 0.4, 21.0]]:
		for c in g.combatants:
			c.spawn(Vector3(-30, 0.05, 15), 0, 0)
		a.spawn(Vector3(-9, 0.05, -2), 0, 0)
		v.spawn(Vector3(-17, 0.05, -2), 0, 0)
		for i in 20:
			await physics_frame
			a.step(UserCmd.new(), 1.0 / 60)
			v.step(UserCmd.new(), 1.0 / 60)
		var cmd := UserCmd.new()
		var to: Vector3 = v.global_position + Vector3.UP * float(zone[1]) - a.eye_pos()
		cmd.yaw = atan2(-to.x, -to.z)
		cmd.pitch = atan2(to.y, Vector2(to.x, to.z).length())
		a.draw_left = 0
		a.scoped = true
		a.velocity = Vector3.ZERO
		cmd.fire = true
		var got := [""]
		var cb := func(_v, _a, _d, z): got[0] = z
		v.hurt.connect(cb)
		a.step(cmd, 1.0 / 60)
		v.hurt.disconnect(cb)
		ok(got[0] == zone[0], "shot at %s registers (got '%s')" % [zone[0], got[0]])
		ok(v.alive == (zone[0] == "legs"), "sniper %s lethality" % zone[0])
	# shotgun: average damage of a shell to the chest, by distance
	for c in g.combatants:
		if c != a and c != v:
			c.spawn(Vector3(28, 0.05, 15), 0, 0)
	a.primary = "shotgun"
	var by_range := []
	for d in [3.0, 10.0, 25.0]:
		var sum := 0.0
		for n in 12:
			a.spawn(Vector3(-30, 0.05, 15), 0, 0)
			v.spawn(Vector3(-30, 0.05, 15 - d), PI, 0)
			a.draw_left = 0
			a.punch = Vector2.ZERO
			for wait in 5:  # hitboxes come back after a death
				await physics_frame
			var pull := UserCmd.new()
			pull.pitch = -atan2(0.4, d)
			a.step(pull, 1.0 / 60)  # finger off the trigger first
			pull.fire = true
			var hits := [0]
			var count := func(_v, _a, _d, _z): hits[0] += 1
			v.hurt.connect(count)
			a.step(pull, 1.0 / 60)
			v.hurt.disconnect(count)
			if hits[0] > 1:
				ok(false, "pellets of one shell count as one hit")
			sum += 100.0 - maxf(v.hp, 0.0)
		by_range.append(sum / 12.0)
	ok(by_range[0] > 95.0 and by_range[1] > 35.0 and by_range[1] < 90.0 and by_range[2] < 20.0, "shotgun rules close up and fades with distance %s" % [by_range])
	# cover: [weapon, muzzle, aim point, bullet arrives]
	var crate := Vector3(-13.4, 0.6, 1.6)
	var far := Vector3(-13.4, 0.6, 3.6)
	for e in [["rifle", true], ["smg", true], ["pistol", true], ["sniper", true], ["knife", false]]:
		ok(_arrives(space, e[0], crate + Vector3(0, 0, -2.0), far) == e[1], "%s through a crate" % e[0])
	var drums := Vector3(8.1, 0.7, -12.9)
	for e in [["rifle", true], ["smg", false], ["sniper", true]]:
		ok(_arrives(space, e[0], drums + Vector3(-1.5, 0, 0), drums + Vector3(1.5, 0, 0)) == e[1], "%s through drums" % e[0])
	for e in [["rifle", false], ["sniper", true]]:
		ok(_arrives(space, e[0], Vector3(-18, 1.5, -7), Vector3(-15, 1.5, -7)) == e[1], "%s through a warehouse wall" % e[0])
	ok(not _arrives(space, "sniper", Vector3(5, 1.3, -7), Vector3(18, 1.3, -7)), "nothing crosses a whole container block")
	ok(not _arrives(space, "sniper", Vector3(-23, 1.5, -20), Vector3(-23, 1.5, -10)), "nothing runs lengthwise through concrete")
	a.primary = "rifle"
	a.spawn(crate + Vector3(0, -0.55, -2.5), PI, 0)
	v.spawn(crate + Vector3(0, -0.55, 1.6), 0, 0)
	for i in 5:
		await physics_frame
	a.draw_left = 0
	a.crouch_amount = 1.0
	v.crouch_amount = 1.0
	a._update_height()
	v._update_height()
	await physics_frame
	await physics_frame
	var peek := UserCmd.new()
	var aim: Vector3 = v.global_position + Vector3.UP * 0.55 - a.eye_pos()
	peek.yaw = atan2(-aim.x, -aim.z)
	peek.pitch = atan2(aim.y, Vector2(aim.x, aim.z).length())
	peek.crouch = true
	peek.fire = true
	var marks := []
	a.pierced.connect(func(_c, _p, _n, s): marks.append(s))
	a.step(peek, 1.0 / 60)
	ok(v.hp < 100.0 and v.hp > 78.0 and v.hurt_through_wall, "a crate weakens the bullet that hits behind it (hp %.0f)" % v.hp)
	ok(marks.slice(0, 2) == ["wood", "wood"], "entry and exit holes are reported %s" % [marks])
	# spawn protection and friendly fire
	v.spawn(Vector3(0, 0, 0), 0, 2.0)
	v.take_damage(50, a, "rifle", "body")
	ok(v.hp == 100, "spawn protection")
	g.combatants[1].take_damage(50, a, "rifle", "body")
	ok(g.combatants[1].hp == 100, "no friendly fire")
	# team mates get out of the player's line of fire, wherever they start
	var blocked := []
	for lane in [false, true]:
		var n := 0
		for sd in 6:
			var mate: Combatant = g.combatants[1]
			var brain: BotBrain = g.brains.filter(func(b): return b.c == mate)[0]
			g.human = a if lane else null
			a.spawn(Vector3(0, 0, 0), sd * TAU / 6, 0.0)
			mate.spawn(a.global_position + Combatant.dir_from(a.yaw, 0) * 2.2, a.yaw, 0.0)
			await physics_frame
			for i in 120:
				mate.step(brain.make_cmd(1.0 / 60), 1.0 / 60)
				var d := mate.global_position - a.global_position
				var f := Combatant.dir_from(a.yaw, 0)
				if i > 45 and d.dot(f) > 0.3 and d.dot(f) < 8.0 and absf(d.dot(f.cross(Vector3.UP))) < 0.5:
					n += 1
		blocked.append(n)
	g.human = null
	print("   line of fire blocked: %d ticks, %d without the rule, of 444" % [blocked[1], blocked[0]])
	ok(blocked[1] < 20 and blocked[1] < blocked[0], "team mates clear the player's line of fire (blocked ticks %d, without the rule %d)" % [blocked[1], blocked[0]])
	g.free()
	await process_frame


## Barricades and turrets, on a real map with one soldier and one of the infected.
func _builds() -> void:
	print("[builds]")
	var g := Game.new()
	g.map_id = "dock"
	root.add_child(g)
	g.setup("zombie", 1, 1, null, 5)
	g.paused = true
	await physics_frame
	await physics_frame
	var a: Combatant = g.combatants[0]
	var z: Combatant = g.combatants[1]
	z.primary = "z_walker"
	a.spawn(Vector3(-14, 0.02, 0), -PI / 2, 0.0)
	var u := UserCmd.new()
	u.yaw = a.yaw
	for i in 20:
		a.step(u, 1.0 / 60)
		await physics_frame
	g.state.phase = MatchState.Phase.LIVE
	var shots := [0]
	a.shot.connect(func(_c, _f, _t, _n, _s): shots[0] += 1)
	for i in 30:  # the button stays down: one barricade, not thirty, and no shooting
		u.build = 1
		u.fire = true
		g._tick_build(a, u)
		a.step(u, 1.0 / 60)
		await physics_frame
	ok(g.builds.size() == 1 and g.parts == Game.START_PARTS - 1 and shots[0] == 0, "one press puts up one barricade and fires nothing")
	ok(g.build_spot(a, "wall").why != "", "nothing goes up inside something else")
	var wall := g.builds[0]
	# it stops walking, and a jump clears it
	u = UserCmd.new()
	u.yaw = a.yaw
	u.move = Vector2(0, 1)
	for i in 60:
		a.step(u, 1.0 / 60)
		await physics_frame
	var held := a.global_position.x < wall.global_position.x
	u.jump = true
	for i in 45:
		a.step(u, 1.0 / 60)
		u.jump = false
		await physics_frame
	ok(held and a.global_position.x > wall.global_position.x + 0.5, "a barricade stops walking but not jumping")
	# the infected breaks it to get at him
	z.spawn(wall.global_position + Vector3(-3, 0.02, 0), -PI / 2, 0.0)
	a.spawn(wall.global_position + Vector3(4, 0.02, 0), PI / 2, 0.0)
	wall.hp = 40.0
	var brain: ZombieBrain = g.controllers[z]
	var t := 0
	while g.builds.size() and t < 900:
		z.step(brain.make_cmd(1.0 / 60), 1.0 / 60)
		t += 1
		await physics_frame
	ok(g.builds.is_empty() and t > 60, "the infected claw a barricade down (%d ticks)" % t)
	# a turret finds it, hits it, and runs dry
	g.parts = 2
	ok(g.build_spot(a, "turret").why != "", "nothing is built on credit")
	g.parts = 3
	a.spawn(Vector3(-14, 0.02, 0), -PI / 2, 0.0)
	for i in 5:
		a.step(UserCmd.new(), 1.0 / 60)
		await physics_frame
	ok(g._raise(a, "turret") and g.parts == 0, "a turret goes up")
	await physics_frame
	z.spawn(g.builds[0].global_position + Vector3(3.5, 0.02, 0), 0.0, 0.0)
	z.tough = 1.0
	g.state.scores[1] = 9
	await physics_frame
	for i in 200:
		g._tick_builds(1.0 / 60)
	ok(not z.alive and g.builds[0].ammo < Build.ROUNDS, "a turret brings one of them down (%s hp, %d rounds left, target %s)" % [z.hp, g.builds[0].ammo, g.builds[0].target])
	g.builds[0].ammo = 0
	z.spawn(z.global_position, 0.0, 0.0)
	for i in 100:
		g._tick_builds(1.0 / 60)
	ok(z.alive, "an empty turret is silent")
	g.resupply()
	ok(g.builds[0].ammo == Build.ROUNDS, "the rest between waves refills it")
	g.free()
	await process_frame


func _shop() -> void:
	print("[shop]")
	Shop.read(null)
	ok(Shop.has("cross_plus") and not Shop.has("skin_ink"), "free items are owned, others are not")
	ok(not Shop.wear("skin_ink"), "cannot wear what is not owned")
	ok(not Shop.buy("skin_brass") and Shop.coins == Shop.START_COINS, "cannot buy without enough points")
	ok(Shop.buy("skin_ink") and Shop.coins == 0 and Shop.wear("skin_ink"), "buying takes the points and gives the item")
	ok(not Shop.buy("skin_ink") and Shop.coins == 0, "nothing is sold twice")
	var f := ConfigFile.new()
	Shop.write(f)
	f.set_value("shop", "badge", "badge_gear")  # an edited file cannot equip what is not owned
	Shop.read(f)
	ok(Shop.has("skin_ink") and Shop.worn.skin == "skin_ink" and Shop.worn.badge == "badge_hex", "purchases are saved and checked")
	Shop.read(null)
	var c := Combatant.new()
	c.kills = 10
	c.headshots = 4
	var sum := 0
	for r in Career.reward(c, 0):
		sum += r[1]
	ok(sum == 30 + 50 + 50 + 12, "points for a won match (%d)" % sum)
	c.free()


func _wire() -> void:
	print("[wire]")
	var good := 0
	var ips := ["192.168.0.7", "192.168.255.254", "10.1.2.3", "10.255.0.1", "172.16.0.9", "172.31.200.4", "100.101.102.103", "127.0.0.1"]
	for ip in ips:
		for p in 4:
			var code := Wire.make_code(ip, Wire.PORT + p, 1234567 + p)
			var back := Wire.read_code(" " + code.to_lower().replace("-", " "))
			good += int(back.get("ip") == ip and back.get("port") == Wire.PORT + p and back.get("secret") == 1234567 + p)
	ok(good == ips.size() * 4, "room codes survive the trip")
	ok(Wire.make_code("8.8.8.8", Wire.PORT, 1) == "" and Wire.make_code("172.32.0.1", Wire.PORT, 1) == "", "no code for addresses on the open internet")
	var u := UserCmd.new()
	u.seq = 77
	u.move = Vector2(-1, 0.5)
	u.yaw = -2.5
	u.pitch = 0.4
	u.fire = true
	u.slot = 3
	u.build = 2
	var raw := Wire.cmd(u, 9, 123.5)
	ok(raw.size() == Wire.CMD_SIZE, "command size")
	var e: Array = Wire.read_cmds(Wire.cmds([raw, raw]))[1]
	ok(e[0].seq == 77 and e[0].fire and not e[0].jump and e[0].slot == 3 and e[0].build == 2 and absf(e[0].yaw + 2.5) < 0.001 and e[0].move.x == -1.0 and e[1] == 9 and e[2] == 123.5, "commands survive the trip")
	u.yaw = NAN
	ok(Wire.read_cmds(Wire.cmds([Wire.cmd(u, 1, 0.0)])).is_empty(), "impossible numbers are refused")
	var r := RandomNumberGenerator.new()
	r.seed = 3
	var alive := 0
	for i in 4000:
		var b := PackedByteArray()
		b.resize(r.randi_range(1, 260))
		for k in b.size():
			b[k] = r.randi() & 255
		Wire.read_cmds(b)
		Wire.read_auth(b)
		Wire.read_seat(b)
		Wire.read_snap(b, 6)
		alive += 1
	ok(alive == 4000, "random bytes do no harm")
	ok(Settings.clean_name("  \u202eabc\n\u200b  ") == "abc" and Settings.clean_name("") == "신병" and Settings.clean_name("가나다라마바사아자차카타").length() == 10, "names are cleaned")
	# a guest cannot act faster than real time
	var s := NetSeat.new()
	s.c = Combatant.new()
	s.c.alive = true
	s.c.life = 1
	var played := 0
	for t in 120:
		var list := []
		for k in 8:
			var c := UserCmd.new()
			c.seq = t * 8 + k + 1
			list.append([c, 1, 0.0])
		s.push(list)
		var c := s.make_cmd(1.0 / 60)
		while c:
			played += 1
			c = s.more()
	ok(played <= 141, "sending eight times too fast gains nothing (%d ticks in 120)" % played)
	s.c.free()


func _arrives(space: PhysicsDirectSpaceState3D, id: String, from: Vector3, to: Vector3) -> bool:
	var none: Array[RID] = []
	var r := Ballistics.trace(space, from, from.direction_to(to), from.distance_to(to), WeaponDefs.get_def(id).get("pierce", 0.0), none, Combatant.LAYER_WORLD)
	return r.surface == ""


func _sim(mode: String, sd: int, level: int) -> void:
	var g := Game.new()
	root.add_child(g)
	g.setup(mode, 5, level, null, sd)
	g.start()
	var st := {built = 0, broken = 0, turret = 0, shots = 0, hits = 0, wall = 0, kills = 0, head = 0, nades = 0, plants = 0, defuses = 0, booms = 0, oob = 0, stuck = 0, overlap = 0, friendly = 0, close = 0, unready = 0, helped = 0, boss = [], rushes = 0, dazed = 0, slams = 0, trodden = 0, born = {}, waves = [], rounds = []}
	var by := {}
	g.shot.connect(func(_c, _f, _t, _n, _s): st.shots += 1)
	g.hurt.connect(func(v, _a, _d, _z):
		st.hits += 1
		if v.hurt_through_wall:
			st.wall += 1)
	g.killed.connect(func(_v, _a, w, z):
		st.kills += 1
		by[w] = by.get(w, 0) + 1
		if z == "head":
			st.head += 1)
	g.built.connect(func(_b): st.built += 1)
	g.unbuilt.connect(func(_b): st.broken += 1)
	g.turret_shot.connect(func(_b, _t): st.turret += 1)
	g.grenade_spawned.connect(func(_g): st.nades += 1)
	g.hurt.connect(func(v, a, _d, _z):
		if v.beast and a and a.beast or a and not a.beast and not v.beast and a != v:
			st.friendly += 1
			printerr("   friendly: %s %s %s" % [v.primary, a.primary, _z]))
	g.spawned.connect(func(c):
		if not c.beast:
			st.helped += int(mode == "zombie" and g.state.is_live())
			return
		st.born[c.primary] = st.born.get(c.primary, 0) + 1
		for o in g.combatants:
			if o.alive and not o.beast and o.global_position.distance_to(c.global_position) < 9.0:
				st.close += 1
				printerr("   born close by: %s %.1f" % [c.primary, o.global_position.distance_to(c.global_position)]))
	g.match_event.connect(func(k, d):
		if k == "wave_clear":
			st.waves.append("%d: %.0fs, %d standing" % [d.n, g.elapsed, g.alive_counts()[0]])
			for c in g.combatants:
				if not c.beast and (not c.alive or c.hp < 100.0 or c.weapons[0].reserve < c.weapons[0].def.reserve):
					st.unready += 1
		if k == "bomb_planted": st.plants += 1
		if k == "bomb_defused": st.defuses += 1
		if k == "bomb_exploded": st.booms += 1
		if k == "round_end": st.rounds.append(("공:" if d.team == g.state.attackers else "수:") + d.reason))
	g.hurt.connect(func(_v, a, _d, z): if a and a.primary == "z_boss": st.trodden += 1)
	g.shock.connect(func(_p): st.slams += 1)
	var met := 0.0
	var doing := 0
	var last := {}
	var still := {}
	Engine.time_scale = 1.0
	var ticks := 0
	var felled := false
	while g.state.phase != MatchState.Phase.OVER and ticks < 60 * 1300:
		await physics_frame
		ticks += 1
		if mode == "zombie":
			var b := g.boss()
			if b and met == 0.0:
				met = g.elapsed
			elif b == null and met > 0.0:
				st.boss.append("%.0fs" % (g.elapsed - met))
				met = 0.0
			var now := b.stunt if b else 0
			if now != doing:
				st.rushes += int(now == Combatant.Stunt.RUSH)
				st.dazed += int(now == Combatant.Stunt.STUN)
			doing = now
		if mode == "zombie" and not felled and g.state.round_no == 2 and g.state.is_live() and g.alive_counts()[1] >= 4:
			felled = true
			g.combatants[1].take_damage(500, null, "bomb", "body")
		if ticks % 6 == 0:
			for i in g.combatants.size():
				for j in i:
					var p := g.combatants[i]
					var q := g.combatants[j]
					var d := p.global_position - q.global_position
					# true capsule-to-capsule distance (standing on a head is contact, not overlap)
					var gap := maxf(0.0, maxf(d.y - (q._capsule.height - 0.7), -d.y - (p._capsule.height - 0.7)))
					if p.alive and q.alive and Vector3(d.x, gap, d.z).length() < 0.66:
						if st.overlap < 3:
							printerr("   overlap ", p.global_position, q.global_position, " clock ", g.state.clock)
						st.overlap += 1
		if ticks % 60 == 0:
			for c in g.combatants:
				var p := c.global_position
				if c.beast and c.alive and g.state.is_live():  # the infected must always find a way
					var chasing := last.has(c) and p.distance_to(last[c]) < 0.15 and c.weapon().since_shot > 3.0
					still[c] = still.get(c, 0) + 1 if chasing else 0
					last[c] = p
					if still[c] == 10:
						st.stuck += 1
						printerr("   infected stands still: ", p)
				if c.beast and not c.alive:
					continue
				if absf(p.x) > 32 or absf(p.z) > 21 or p.y < -0.5 or p.y > 6:
					st.oob += 1
				if c.alive and mode == "tdm" and g.state.is_live() and last.has(c) and p.distance_to(last[c]) < 0.3:
					still[c] = still.get(c, 0) + 1
					if still[c] == 15:
						st.stuck += 1
						printerr("   idle 15s: ", c.display_name, " at ", p)
				else:
					still[c] = 0
				last[c] = p
	print("[sim %s seed %d level %d] %.0fs score %s %s weapons %s" % [mode, sd, level, ticks / 60.0, g.state.scores, st, by])
	ok(g.state.phase == MatchState.Phase.OVER, "match finishes")
	ok(st.kills > 15, "bots fight")
	ok(st.oob == 0, "nobody leaves the map")
	ok(st.overlap == 0, "soldiers never overlap (%d)" % st.overlap)
	ok(st.stuck == 0, "no bot stands idle")
	if mode == "bomb":
		ok(st.plants > 0, "bots plant")
	if mode == "zombie":
		ok(g.state.scores[0] >= 3 and g.state.winner == (0 if g.state.scores[0] == MatchState.WAVES else 1), "the squad gets somewhere, and the outcome fits (%d waves)" % g.state.scores[0])
		ok(st.friendly == 0 and st.close == 0, "nobody hurts their own side, and none of the infected appears close by")
		ok(st.built > 3 and st.broken > 0 and st.turret > 50, "barricades go up and come down, turrets fire (%d, %d, %d)" % [st.built, st.broken, st.turret])
		ok(st.helped > 0, "bots pick up fallen team-mates (%d)" % st.helped)
		ok(g.state.scores[0] < 5 or st.born.get("z_boss", 0) >= 1 and st.rushes > 0 and st.slams > 0, "the crusher shows up and uses its moves")
		ok(st.unready == 0, "after a wave everyone is back, healed and resupplied")
		ok(st.born.get("z_runner", 0) > 0 and (g.state.scores[0] < 5 or st.born.get("z_brute", 0) > 0), "all kinds of infected show up %s" % st.born)
	g.free()
	await process_frame
