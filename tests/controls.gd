extends SceneTree
## Drives the real game with synthetic keyboard and mouse events, start to finish.
## godot --headless --path . --fixed-fps 60 --script tests/controls.gd [-- OUT_DIR]

class Idle:
	func make_cmd(_dt: float) -> UserCmd:
		return UserCmd.new()

var fails := 0
var checks := 0
var main: Main
var me: Combatant


const DEVICE := 77


func ok(cond: bool, what: String) -> void:
	checks += 1
	print("  ok    " if cond else "  FAIL  ", what)
	if not cond:
		fails += 1


func key(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = down
	e.device = DEVICE
	Input.parse_input_event(e)


func click(b: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = b
	e.pressed = down
	e.position = root.size / 2
	e.device = DEVICE
	Input.parse_input_event(e)


func mouse(d: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.relative = d
	e.screen_relative = d
	e.position = root.size / 2
	e.device = DEVICE
	Input.parse_input_event(e)


var cut := 0


func ticks(n: int) -> void:
	for i in n:
		await physics_frame
		if main and main.view and main.view.arm_end_visible():
			cut += 1
	await process_frame


func tap(k: Key) -> void:
	key(k, true)
	await ticks(3)
	key(k, false)
	await ticks(1)


func place(yaw := -PI / 2, pos := Vector3(-20.5, 0.05, -2.0)) -> void:
	me.spawn(pos, yaw, 0)
	main.input.on_spawn(me)
	await ticks(50)


func snap(n: String) -> void:
	var a := OS.get_cmdline_user_args()
	if a.size():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("%s/ctl_%s.png" % [a[0], n])


func _initialize() -> void:
	_run()


func _run() -> void:
	Settings.persist = false
	Settings.mode = "tdm"
	Settings.primary = "rifle"
	main = load("res://scenes/main.tscn").instantiate()
	main.min_load = false
	root.add_child(main)
	await ticks(10)
	# picking the other map swaps the scene behind the menu, and back
	for want in ["station", "dock"]:
		var picked := false
		for b in main.menu._body.find_children("*", "Button", true, false):
			if b.text == Arena.MAPS[want].title:
				b.button_pressed = true
				b.pressed.emit()
				picked = true
				break
		await ticks(4)
		ok(picked and main._backdrop.arena.id == want and main.menu.solids == main._backdrop.arena.solids, "menu switches to the %s map" % want)
	main.menu._main_button.pressed.emit()
	while main.game == null or main.game.paused:
		await process_frame
	main.input.only_device = DEVICE
	me = main.game.human
	ok(me != null and not main.menu.visible, "start button begins a match with a human")
	for c in main.game.combatants:
		if c != me:
			main.game.controllers[c] = Idle.new()
	var foe: Combatant = main.game.combatants[5]
	var pal: Combatant = main.game.combatants[1]
	await ticks(200)
	ok(main.game.state.is_live(), "round goes live")

	ok(main.hud.size.is_equal_approx(root.get_visible_rect().size) and main.hud.size.x > 100, "HUD covers the screen, so the crosshair is centred")

	await place()
	var p0 := me.global_position
	key(KEY_W, true)
	await ticks(30)
	var run := me.velocity.length()
	ok(me.global_position.x - p0.x > 1.5, "W runs forward")
	key(KEY_SHIFT, true)
	await ticks(20)
	ok(me.velocity.length() < run * 0.6 and me.velocity.length() > 1.0, "Shift walks")
	key(KEY_SHIFT, false)
	key(KEY_C, true)
	await ticks(20)
	ok(me.crouch_amount > 0.95 and me.velocity.length() < run * 0.6, "C crouches and slows")
	key(KEY_C, false)
	key(KEY_W, false)
	await ticks(20)
	ok(me.crouch_amount < 0.05 and me.velocity.length() < 0.1, "releases return to standing still")

	var y0 := main.input.yaw
	mouse(Vector2(100, -40))
	await ticks(2)
	ok(main.input.yaw < y0 and me.yaw < y0 and me.pitch > 0.05, "mouse turns the view")

	await place()
	key(KEY_SPACE, true)
	await ticks(3)
	key(KEY_SPACE, false)
	await ticks(8)
	var am := me.weapon().ammo
	ok(not me.is_on_floor() and me.global_position.y > 0.4, "Space jumps")
	click(MOUSE_BUTTON_LEFT, true)
	await ticks(3)
	ok(not me.is_on_floor() and me.weapon().ammo < am, "jump shot fires in the air")
	click(MOUSE_BUTTON_LEFT, false)
	await ticks(50)
	key(KEY_C, true)
	await ticks(20)
	await tap(KEY_SPACE)
	await ticks(5)
	ok(me.global_position.y > 0.3 and me.crouch_amount > 0.9, "crouch jump")
	key(KEY_C, false)

	await place()
	var gap0 := main.hud.crosshair_gap()
	var cam0 := main.view.cam.rotation.x
	click(MOUSE_BUTTON_LEFT, true)
	var side := 0.0
	for i in 55:
		await ticks(1)
		side = maxf(side, absf(me.punch.x))
	var climb := rad_to_deg(main.view.cam.rotation.x - cam0)
	await snap("recoil")
	ok(me.weapon().ammo <= 22, "holding the trigger is automatic fire")
	ok(climb > 2.0, "recoil lifts the view (%.1f deg)" % climb)
	ok(side > 0.3, "recoil sways sideways (%.1f deg)" % side)
	ok(main.hud.crosshair_gap() > gap0 + 5.0, "crosshair opens while spraying (%.0f to %.0f px)" % [gap0, main.hud.crosshair_gap()])
	click(MOUSE_BUTTON_LEFT, false)
	await ticks(70)
	ok(absf(rad_to_deg(main.view.cam.rotation.x - cam0)) < 0.3, "recoil recovers after release")
	# pull the mouse down during a burst: the view must not sink afterwards
	await place()
	me.weapon().ammo = 30
	var aim0 := main.view.cam.rotation.x
	click(MOUSE_BUTTON_LEFT, true)
	for i in 50:
		# a player who pulls down only as far as the view has risen
		var up := main.view.cam.rotation.x - aim0
		if up > 0.0:
			mouse(Vector2(0, up / 0.0022))
		await ticks(1)
	click(MOUSE_BUTTON_LEFT, false)
	var held := rad_to_deg(main.view.cam.rotation.x - aim0)
	await ticks(70)
	var rest := rad_to_deg(main.view.cam.rotation.x - aim0)
	ok(held < climb - 1.0, "pulling down controls recoil (%.1f deg instead of %.1f)" % [held, climb])
	ok(absf(rest) < 0.9, "aim stays put after a controlled burst (%.2f deg)" % rest)
	main.input.pitch = 0.0
	await tap(KEY_R)
	await ticks(5)
	await snap("reload")
	ok(me.weapon().reload_left > 0, "R reloads")
	await ticks(140)
	ok(me.weapon().ammo == 30, "reload fills the magazine")

	for i in [1, 2, 3, 0]:
		await tap(KEY_1 + i)
		await ticks(45)
		await snap("slot%d" % (i + 1))
		if i == 2:
			for n in 2:
				click(MOUSE_BUTTON_LEFT, true)
				await ticks(2)
				click(MOUSE_BUTTON_LEFT, false)
				await ticks(4)
				await snap("slash%d_a" % n)
				await ticks(6)
				await snap("slash%d_b" % n)
				await ticks(40)
		ok(me.current == i, "key %d selects %s" % [i + 1, me.weapon().def.name])
	await ticks(40)

	# kill an enemy with the mouse, checking K/D bookkeeping
	foe.spawn(me.global_position + Vector3(6, 0, 0), PI / 2, 0)
	pal.spawn(Vector3(-28, 0.05, 0), 0, 0)
	pal.damage_from.clear()
	await ticks(5)
	foe.damage_from[pal] = 45.0
	var k0 := me.kills
	click(MOUSE_BUTTON_LEFT, true)
	await ticks(45)
	click(MOUSE_BUTTON_LEFT, false)
	ok(not foe.alive and me.kills == k0 + 1 and foe.deaths == 1, "aimed fire kills; kill and death are counted")
	ok(pal.assists == 1, "assist is counted")
	ok(main.game.state.scores[0] >= 1, "team score rises")
	ok(main.hud.feed.size() > 0 and main.hud.kill_t > 0, "kill feed and kill notice appear")
	await snap("kill")

	# bodies block each other
	await place()
	pal.spawn(me.global_position + Vector3(2, 0, 0), 0, 0)
	key(KEY_W, true)
	await ticks(60)
	key(KEY_W, false)
	var gap := Vector2(me.global_position.x - pal.global_position.x, me.global_position.z - pal.global_position.z).length()
	ok(gap > 0.66 and me.global_position.x < pal.global_position.x, "cannot walk through a teammate (%.2f m apart)" % gap)
	pal.spawn(Vector3(-28, 0.05, 0), 0, 0)

	# sniper
	me.primary = "sniper"
	main.input.next_primary = "sniper"
	await place()
	foe.spawn(me.global_position + Vector3(11, 0, 0), PI / 2, 0)
	await ticks(5)
	click(MOUSE_BUTTON_RIGHT, true)
	await ticks(2)
	click(MOUSE_BUTTON_RIGHT, false)
	await ticks(25)
	ok(me.scoped and main.view.cam.fov < 25.0, "right click scopes in (fov %.0f)" % main.view.cam.fov)
	await snap("scope")
	click(MOUSE_BUTTON_LEFT, true)
	await ticks(3)
	click(MOUSE_BUTTON_LEFT, false)
	ok(not foe.alive, "scoped shot kills in one hit")
	ok(not me.scoped and not me.weapon().can_fire(), "bolt action: unscopes and must cycle")

	# grenade
	await place()
	await tap(KEY_4)
	await ticks(35)
	click(MOUSE_BUTTON_LEFT, true)
	await ticks(3)
	await ticks(7)
	await snap("pin")
	await ticks(20)
	ok(main.game.grenades.is_empty() and me.throw_t > Combatant.THROW_WINDUP, "holding the button keeps the arm back")
	await snap("cocked")
	click(MOUSE_BUTTON_LEFT, false)
	await ticks(5)
	ok(main.game.grenades.size() == 1, "releasing throws the grenade")
	await snap("throw")
	await ticks(150)
	ok(main.game.grenades.is_empty() and me.current == 0, "grenade explodes, primary returns")

	# death and respawn
	me.take_damage(74, foe, "rifle", "body")
	await ticks(6)
	await snap("low")
	var d0 := me.deaths
	me.take_damage(500, foe, "rifle", "body")
	await ticks(5)
	ok(me.deaths == d0 + 1 and not me.alive, "player death is counted")
	ok(main.hud._end.get("w") == "rifle" and main.hud._end.dist > 0.0, "the death note knows how it happened")
	await snap("dead")
	await ticks(190)
	ok(me.alive and me.hp == 100, "player respawns")

	await tap(KEY_ESCAPE)
	ok(main.menu.visible and main.game.paused, "Esc pauses")
	await snap("pause")
	await tap(KEY_ESCAPE)
	ok(not main.menu.visible and not main.game.paused, "Esc resumes")
	var m0: int = Career.data.matches
	main.game.state._finish()
	await ticks(5)
	ok(Career.data.matches == m0 + 1 and Career.data.kills >= 2, "match result goes to the career record")
	await snap("result")
	await ticks(230)
	ok(main.results != null and main.game == null and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED, "result screen follows the match")
	ok(main.results.res.me.kills >= 2 and main.results.res.got.size() > 1 and Shop.coins > Shop.START_COINS, "it shows own kills and the points earned")
	await snap("results")
	main.results._buttons.get_child(0).pressed.emit()
	while main.game == null or main.game.paused:
		await process_frame
	ok(main.results == null and main.game.human != null, "one more match starts from the result screen")
	main.leave()
	await ticks(3)
	Shop.coins = 1000
	main.menu.show_tab("shop")
	await ticks(3)
	main.menu._body.find_child("skin_ice", true, false).pressed.emit()
	await ticks(3)
	ok(main._backdrop._dummy.skin == "skin_ice" and Shop.worn.skin == "skin_plain", "the shop shows a paint before it is bought")
	main.menu._body.find_child("Take", true, false).pressed.emit()
	await ticks(3)
	ok(Shop.coins == 400 and Shop.worn.skin == "skin_ice", "buying from the shop equips it")
	main.menu.show_tab("play")
	await ticks(3)

	# choosing the zombie mode, and meeting one
	main.menu._body.find_child("Mode", true, false).pressed.emit()
	await ticks(3)
	ok(main.menu._modes != null and main.menu._modes._cards.size() == 3, "the mode card opens a choice of three")
	main.menu._modes._cards[2].pressed.emit()
	await ticks(3)
	ok(main.menu._modes == null and Settings.mode == "zombie", "picking one returns to the menu")
	Settings.team_size = 3
	await main.start_match(4)
	me = main.game.human
	for c in main.game.combatants:
		if c != me:
			main.game.controllers[c] = Idle.new()
	await ticks(200)
	var mate: Combatant = main.game.combatants[1]
	mate.protect_left = 0.0
	mate.take_damage(500, main.game.combatants[-1], "z_walker", "body")
	await place(-PI / 2, mate.global_position + Vector3(-1.0, 0.05, 0))
	await ticks(320)
	ok(main.models[mate].visible and main.game.can_use(me) == "revive", "a fallen team-mate stays there and can be helped")
	await snap("fallen")
	key(KEY_E, true)
	await ticks(100)
	ok(not mate.alive and me.busy, "helping takes time")
	await snap("revive")
	await ticks(90)
	key(KEY_E, false)
	ok(mate.alive and mate.hp == Game.REVIVE_HP and me.defuses == 1 and not me.busy, "then they stand up with half their health")
	await ticks(20)
	await snap("revived")
	# putting up a barricade by hand
	await place(-PI / 2, Vector3(-14, 0.05, 0))
	await ticks(10)
	var ammo := me.weapon().ammo
	key(KEY_B, true)
	key(KEY_B, false)
	await ticks(12)
	ok(me.building == 1 and main.works_view._ghosts.wall.visible and main.works_view.spot.why == "", "B shows where a barricade would go")
	await snap("build_ghost")
	click(MOUSE_BUTTON_LEFT, true)
	await ticks(20)
	click(MOUSE_BUTTON_LEFT, false)
	await ticks(3)
	ok(main.game.builds.size() == 1 and main.game.parts == Game.START_PARTS - 1 and me.weapon().ammo == ammo, "a click puts it up, without firing")
	await place(PI / 2, Vector3(-14, 0.05, 0))
	for i in 2:
		key(KEY_B, true)
		key(KEY_B, false)
		await ticks(2)
	await ticks(8)
	click(MOUSE_BUTTON_LEFT, true)
	click(MOUSE_BUTTON_LEFT, false)
	await ticks(8)
	ok(main.game.builds.size() == 2 and main.game.builds[1].kind == "turret" and main.game.parts == 0, "B twice: a turret %s" % main.works_view.spot)
	await snap("build_turret")
	click(MOUSE_BUTTON_RIGHT, true)
	click(MOUSE_BUTTON_RIGHT, false)
	await ticks(4)
	ok(me.building == 0 and not me.scoped, "right click goes back to the weapon")
	click(MOUSE_BUTTON_LEFT, true)
	await ticks(6)
	click(MOUSE_BUTTON_LEFT, false)
	ok(me.weapon().ammo < ammo, "which fires again")
	main.leave()
	await ticks(3)
	Settings.team_size = 1
	await main.start_match(5)
	me = main.game.human
	ok(main.game.combatants.size() == 1 + MatchState.HORDE and not main.models[main.game.combatants[1]].visible, "alone against the horde, which is not here yet")
	await ticks(200)
	var z: Combatant = main.game.combatants[1]
	for c in main.game.combatants:
		if c.beast:
			main.game.controllers[c] = Idle.new()
	main.game._spawn_t = 999.0
	if not z.alive:
		z.primary = "z_walker"
		main.game._spawn(z, Transform3D.IDENTITY, 0.0)
	await place(-PI / 2, Vector3(-20.5, 0.05, -2.0))
	z.global_position = me.global_position + Vector3(1.2, 0, 0)
	z.rotation.y = PI / 2
	main.game.controllers[z] = ZombieBrain.new(z, main.game, 1, 3)
	await ticks(20)
	ok(me.hp == 100.0 and z.throw_t >= 0.0, "arms go up before the blow")
	await ticks(40)
	ok(me.hp < 100.0, "claws hurt")
	# the crusher: its wave runs under a jump, its charge ends at the wall
	var big: Combatant = main.game.combatants[-1]
	z.global_position = Vector3(20, 0.05, 10)
	main.game.controllers[z] = Idle.new()
	big.tough = 34.0
	main.game._spawn(big, Transform3D.IDENTITY, 0.0)
	main.game.controllers[big] = Idle.new()
	big.global_position = me.global_position + Vector3(5, 0, 0)
	me.hp = 100.0
	await ticks(30)
	ok(main.game.boss() == big and main.boss_view._core.visible, "the crusher is there")
	main.game.slam(big)
	await ticks(18)
	key(KEY_SPACE, true)
	await ticks(4)
	key(KEY_SPACE, false)
	await ticks(50)
	ok(me.hp == 100.0, "jumping lets the shock wave pass")
	main.game.slam(big)
	await ticks(60)
	ok(me.hp < 100.0, "standing still does not")
	me.hp = 100.0
	await ticks(60)
	var h0 := big.hp
	big.take_damage(100, me, "rifle", "body")
	var plain := h0 - big.hp
	big.stunt = Combatant.Stunt.STUN
	big.take_damage(100, me, "rifle", "body")
	ok(is_equal_approx(h0 - big.hp, plain * 3.0), "a dazed crusher takes twice the damage")
	me.weapons[0].reserve = 5
	big.take_damage(99999, me, "rifle", "body")
	ok(main.game.state.bosses == 1 and me.weapons[0].reserve == me.weapons[0].def.reserve, "bringing it down resupplies the squad")
	me.hp = 60.0
	var left: int = main.game.state.scores[1]
	var reserve := me.weapons[0].reserve
	me.weapons[0].reserve -= 20
	z.take_damage(500, me, "rifle", "head")
	ok(main.game.state.scores[1] == left - 1 and me.weapons[0].reserve > reserve - 20, "a kill counts down the wave and turns up a few rounds")
	main.game.state.scores[1] = 1
	main.game.state.on_kill(0, 1)
	ok(me.hp == 100.0 and me.weapons[0].reserve == me.weapons[0].def.reserve and not main.game.state.is_live(), "a cleared wave heals, resupplies and gives a rest")
	main.game.state.clock = 0.05
	await ticks(5)
	ok(main.game.state.round_no == 2 and main.game.state.is_live(), "then the next wave starts")
	me.take_damage(999, z, "z_walker", "body")
	await ticks(3)
	ok(main.game.state.phase == MatchState.Phase.OVER and main.game.state.winner == 1, "the last survivor falling ends it")
	await ticks(230)
	ok(main.results != null and main.results.res.rows.size() == 1, "result screen lists survivors only")
	main.leave()
	await ticks(3)
	Settings.team_size = 5

	# plant and defuse by hand
	Settings.mode = "bomb"
	await main.start_match(9)
	me = main.game.human
	for c in main.game.combatants:
		if c != me:
			main.game.controllers[c] = Idle.new()
	await ticks(200)
	await place(0, main.game.arena.sites.A + Vector3.UP * 0.05)
	key(KEY_E, true)
	await ticks(120)
	await snap("plant")
	await ticks(110)
	key(KEY_E, false)
	ok(main.game.state.bomb_planted, "holding E plants the bomb")
	main.game.state.attackers = 1
	key(KEY_E, true)
	await ticks(120)
	await snap("defuse")
	await ticks(200)
	key(KEY_E, false)
	ok(not main.game.state.bomb_planted and main.game.state.scores[0] == 1, "holding E defuses the bomb")
	ok(cut == 0, "no arm is ever seen cut off (%d ticks)" % cut)
	print("%d checks, %d failed" % [checks, fails])
	main.queue_free()
	await process_frame
	quit(1 if fails else 0)
