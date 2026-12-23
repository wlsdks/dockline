class_name Main
extends Node
## Wires menu, simulation and presentation together.

var game: Game
var input := PlayerInput.new()
var view: PlayerView
var hud: Hud
var fx: Fx
var sfx := Sfx.new()
var menu := Menu.new()
var net := Net.new()
var room_ui: Room
var results: Results
var models := {}
var spectate := false  ## tools only: let a bot play the first slot
var _ui := CanvasLayer.new()
var _backdrop: Backdrop
var _loading := false
var min_load := true  ## tests skip the briefing's minimum display time
var _bomb: Node3D
var _beep := 0.0
var _count := 0  ## last second announced
var _close := false  ## the end has been announced
var _over_t := -1.0
var _got: Array = []
var _plan := {}
var _abort := false
const VOICE := {"z_brute": 0.64, "z_runner": 1.27, "z_boss": 0.42}  ## pitch of throats
var _groan := 2.0
var boss_view: BossView
var works_view: WorksView


func _ready() -> void:
	if Settings.persist:
		Settings.load_file()
	Career.load_file()
	PlayerInput.register_actions()
	add_child(sfx)
	add_child(input)
	add_child(net)
	add_child(_ui)
	_ui.add_child(menu)
	menu.start_pressed.connect(start_match)
	menu.resume_pressed.connect(resume)
	menu.leave_pressed.connect(leave)
	menu.changed.connect(_apply_settings)
	get_tree().node_added.connect(_voice)
	menu.bought.connect(func(): sfx.ui("buy", -8.0))
	menu.preview.connect(func(skin):
		if _backdrop:
			_backdrop.try_on = skin
			_backdrop.refresh())
	menu.host_pressed.connect(_host)
	menu.join_pressed.connect(_join)
	net.joined.connect(_open_room)
	net.closed.connect(_net_closed)
	net.stopped.connect(_net_stopped)
	net.starting.connect(func(plan):
		_abort = false
		run_plan(plan))
	net.left.connect(_net_left)
	_apply_settings()
	_to_menu()


func _apply_settings() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(0.0001, Settings.volume)))
	input.next_primary = Settings.primary
	if net.active() and game:
		net.choose({primary = Settings.primary})
	if _backdrop and _backdrop.cast.is_empty() and _backdrop.arena.id != Settings.map:  # another map was picked
		_backdrop.free()
		_show_backdrop()
		menu.show_tab.call_deferred("play")
		menu.queue_redraw()
	elif _backdrop:
		_backdrop.refresh()
	var want := DisplayServer.WINDOW_MODE_FULLSCREEN if Settings.fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	var now := DisplayServer.window_get_mode()
	if (now == DisplayServer.WINDOW_MODE_FULLSCREEN) != Settings.fullscreen:
		DisplayServer.window_set_mode(want)


## Every button in the game answers the hand.
func _voice(n: Node) -> void:
	if n is BaseButton:
		n.pressed.connect(func(): sfx.ui("click", -12.0))
		n.mouse_entered.connect(func(): if not n.disabled: sfx.ui("hover", -26.0))


## Paints and the like take a moment to build; say so before the screen stops.
func _host(ip: String) -> void:
	menu.say("방을 만드는 중", true)
	await _frames(3)
	menu.say(net.open_room(ip))


func _join(code: String) -> void:
	var err := net.join(code)
	menu.say(err if err else "방을 찾는 중", err == "")


func _open_room() -> void:
	menu.say("")
	menu.visible = false
	if results:
		return  # they come back by themselves
	if room_ui == null:
		room_ui = Room.new()
		room_ui.net = net
		room_ui.leave_pressed.connect(leave_room)
		_ui.add_child(room_ui)


func leave_room() -> void:
	net.close()
	_to_menu()


func _net_closed(reason: String) -> void:
	menu.say(reason)
	if _loading:
		_abort = true
	elif results == null:
		leave()
		menu.show_tab("friends")


## The host ended the match before it was decided.
func _net_stopped() -> void:
	if _loading:
		_abort = true
	elif game:
		_back_to_room()


func _net_left(seat: int) -> void:
	if game == null or not net.is_host():
		return
	for c in game.combatants:
		if c.seat == seat:
			if hud and hud.visible:
				hud.say("%s 나감" % c.display_name, "봇이 대신 싸웁니다")
			game.hand_to_bot(c, _plan.difficulty)


func _back_to_room() -> void:
	_clear()
	input.enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if _backdrop == null:
		_show_backdrop()
	_open_room()


func _to_menu() -> void:
	if room_ui:
		room_ui.queue_free()
		room_ui = null
	if _backdrop:
		_backdrop.free()
	_show_backdrop()
	menu.open(false)


func _show_backdrop() -> void:
	_backdrop = Backdrop.new()
	add_child(_backdrop)
	menu.solids = _backdrop.arena.solids


## Against bots, with the player's own settings.
func start_match(p_seed := 0) -> void:
	if not net.active():
		await run_plan({map = Settings.map, mode = Settings.mode, team_size = Settings.team_size, difficulty = Settings.difficulty, seed = p_seed, lineup = []})


func run_plan(plan: Dictionary) -> void:
	if _loading:
		return
	var online: bool = plan.lineup.size() > 0
	_plan = plan
	_loading = true
	Settings.save_file()
	var load_ui := Loading.new()
	load_ui.solids = menu.solids
	load_ui.stage = Arena.MAPS[plan.map].stage
	load_ui.map = plan.map
	load_ui.mode = plan.mode
	load_ui.team_size = plan.team_size
	_ui.add_child(load_ui)
	load_ui.progress = 0.25
	await _frames(3)
	menu.visible = false
	if room_ui:
		room_ui.queue_free()
		room_ui = null
	_clear()
	if _backdrop:
		_backdrop.free()
		_backdrop = null
	game = NetGame.new() if online and not net.is_host() else Game.new()
	game.map_id = plan.map
	game.lineup = plan.lineup
	var relay: NetHost
	if online:
		game.seats[net.my_seat] = input
		if net.is_host():
			relay = NetHost.new()
			for e in plan.lineup:
				if e.seat > 1:
					relay.seats[e.seat] = NetSeat.new()
					game.seats[e.seat] = relay.seats[e.seat]
		else:
			(game as NetGame).net = net
	add_child(game)
	game.setup(plan.mode, plan.team_size, plan.difficulty, null if spectate else input, plan.seed)
	load_ui.solids = game.arena.solids
	if plan.mode == "zombie":
		game.arena.night()
	if game.human:
		game.human.primary = Settings.primary if not online else game.human.primary
	game.paused = true
	load_ui.game = game
	load_ui.stage = "병력을 배치하는 중"
	load_ui.progress = 0.55
	await _frames(2)
	fx = Fx.new()
	add_child(fx)
	view = PlayerView.new()
	view.game = game
	view.input = input
	view.models = models
	add_child(view)
	var team := game.human.team if game.human else 0
	for c in game.combatants:
		var m := SoldierModel.new()
		c.add_child(m)
		m.setup(c, c.team == team)
		models[c] = m
	if plan.mode == "zombie":
		boss_view = BossView.new()
		boss_view.game = game
		boss_view.view = view
		boss_view.fx = fx
		boss_view.sfx = sfx
		add_child(boss_view)
		works_view = WorksView.new()
		works_view.game = game
		works_view.fx = fx
		works_view.sfx = sfx
		add_child(works_view)
	input.can_build = plan.mode == "zombie"
	hud = Hud.new()
	hud.game = game
	hud.view = view
	hud.works = works_view
	_ui.add_child(hud)
	_ui.move_child(hud, 0)
	hud.visible = false
	game.shot.connect(_on_shot)
	game.pellet.connect(_on_pellet)
	game.hurt.connect(_on_hurt)
	game.pierced.connect(func(_c, pos, normal, surface): fx.impact(pos, normal, surface))
	game.killed.connect(_on_killed)
	game.sound.connect(_on_sound)
	game.spawned.connect(func(c):
		models[c].on_spawn()
		hud.forget(c)
		if c.lies and game.state.is_live():  # picked up in the middle of a wave
			sfx.ui("start", -10.0, 1.3)
			hud.say("다시 일어났습니다" if c == game.human else "%s 복귀" % c.display_name, "동료가 일으켜 주었습니다" if c == game.human else "", 1.8, Kit.GOOD))
	game.grenade_spawned.connect(_on_grenade)
	game.explosion.connect(_on_explosion)
	game.match_event.connect(_on_event)
	game.start()
	if relay:
		game.add_child(relay)
		relay.attach(game, net)
		net.relay = relay
	_over_t = -1.0
	_close = false
	load_ui.stage = "장비를 점검하는 중"
	load_ui.progress = 0.8
	await _warm_up()
	load_ui.progress = 1.0
	load_ui.stage = "출격 준비 완료"
	if online:
		load_ui.stage = "다른 사람을 기다리는 중"
		net.mark_loaded()
		var since := Time.get_ticks_msec()
		while net.waiting((Time.get_ticks_msec() - since) / 1000.0):
			await get_tree().process_frame
	while min_load and not load_ui.settled():
		await get_tree().process_frame
	load_ui.finish()
	_loading = false
	if online and (_abort or not net.active()):
		_abort = false
		if net.active():
			_back_to_room()
		else:
			leave()
			menu.show_tab("friends")
		return
	hud.visible = true
	if online:
		for c in game.combatants:  # anyone who left before the scene existed
			if relay and c.seat > 1 and net.person(c.seat).is_empty():
				_net_left(c.seat)
		net.take_events()
	_announce_round()
	resume()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## Draw every effect once behind the briefing so nothing compiles mid-fight.
func _warm_up() -> void:
	await _frames(2)
	var cam := view.cam
	var p := cam.global_position - cam.global_basis.z * 3.0
	var props := Node3D.new()
	add_child(props)
	props.global_position = p
	for id in WeaponDefs.ALL.keys() + ["charge"]:
		props.add_child(GunModel.build(id))
		props.add_child(GunModel.build(id, view.target.team, true, view.target.skin))
	fx.explosion(p, false)
	fx.muzzle(p, Vector3.UP, false)
	fx.casing(Transform3D(Basis.IDENTITY, p), Vector3.ZERO, p.y - 1.0, "rifle")
	fx.tracer(p, p - cam.global_basis.z * 8.0)
	fx.impact(p, Vector3.UP, "wood")
	fx.impact(p, Vector3.UP, "flesh")
	fx.impact(p, Vector3.UP, "snow")
	if boss_view:
		boss_view.warm(p, true)
		works_view.warm(p, true)
		for kind in Build.DEFS:
			props.add_child(WorksView._model(kind))
		models[game.combatants[-1]].set_process(false)
		models[game.combatants[-1]].visible = true
		models[game.combatants[-1]].global_position = p
	for id in ["rifle", "pistol", "knife", "grenade", "smg", "shotgun", "sniper"]:
		for w in view.target.weapons:
			if w.id == id:
				view.target.current = view.target.weapons.find(w)
				await _frames(2)
	view.target.current = 0
	await _frames(10)
	if boss_view:
		boss_view.warm(p, false)
		works_view.warm(p, false)
		models[game.combatants[-1]].set_process(true)
		models[game.combatants[-1]].visible = false
		models[game.combatants[-1]].position = Vector3.ZERO
	props.queue_free()
	fx.clear()


func _clear() -> void:
	for n in [game, view, hud, fx, _bomb, results, boss_view, works_view]:
		if is_instance_valid(n):
			n.queue_free()
	game = null
	results = null
	view = null
	hud = null
	fx = null
	_bomb = null
	boss_view = null
	works_view = null
	models = {}
	input.who = null


func resume() -> void:
	menu.visible = false
	Settings.save_file()
	if game:
		game.paused = false
	input.release_all()
	input.enabled = true
	if not spectate:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func pause() -> void:
	game.paused = not net.active()  # with friends the match goes on behind the menu
	input.release_all()
	input.enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	menu.leave_text = "경기 끝내고 대기방으로" if net.is_host() else "경기 나가기"
	menu.open(true)


func leave() -> void:
	if net.is_host() and game:  # ending the match keeps the room
		net.finish_match(true)
		_back_to_room()
		return
	net.close()
	_clear()
	input.enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_to_menu()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and game and input.only_device < 0 and not _loading and not menu.visible and not spectate and game.state.phase != MatchState.Phase.OVER:
		pause()


func _unhandled_key_input(e: InputEvent) -> void:
	if e.pressed and not e.echo and e.keycode == KEY_ESCAPE and game and not _loading and game.state.phase != MatchState.Phase.OVER:
		if menu.visible:
			resume()
		else:
			pause()


func _process(dt: float) -> void:
	if game == null or game.paused:
		return
	var st := game.state
	if is_instance_valid(_bomb) and view:
		_bomb.visible = not view.defusing()
	_announce(st)
	if st.mode == "zombie":
		_moan(dt)
	if st.bomb_planted and st.is_live():
		_beep -= dt
		if _beep <= 0.0:
			_beep = clampf(st.fuse / 30.0, 0.12, 1.0)
			sfx.at("beep", st.bomb_pos + Vector3.UP * 0.2, 4.0)
	if _over_t > 0.0:
		_over_t -= dt
		hud.leave_in = _over_t
		if _over_t <= 0.0:
			_show_results()


## The infected are heard before they are seen.
func _moan(dt: float) -> void:
	_groan -= dt
	if _groan > 0.0 or view.target == null:
		return
	var near := game.combatants.filter(func(c): return c.beast and c.alive and c.global_position.distance_to(view.target.global_position) < 26.0)
	_groan = randf_range(0.5, 1.5) if near.size() > 2 else randf_range(1.2, 3.0)
	if near.size():
		var c: Combatant = near.pick_random()
		sfx.at("groan", c.global_position + Vector3.UP * 1.6, -3.0, VOICE.get(c.primary, 1.0))


## Seconds before the start and at the very end, and one word when the match is nearly won.
func _announce(st: MatchState) -> void:
	var left := ceili(st.clock)
	if left != _count and (st.phase == MatchState.Phase.FREEZE and left in [1, 2, 3] or st.is_live() and st.mode != "zombie" and not st.bomb_planted and left <= 10 and left > 0 or st.mode == "zombie" and st.phase == MatchState.Phase.ROUND_END and left in [1, 2, 3]):
		sfx.ui("tick", -10.0, 1.0 if st.phase == MatchState.Phase.FREEZE else 1.25)
	_count = left
	if _close or st.mode != "tdm" or not st.is_live() or game.human == null:
		return
	var mine := game.human.team
	for t in 2:
		if st.kill_target - st.scores[t] <= 5 and st.kill_target > 10:
			_close = true
			hud.say("승리까지 %d킬" % (st.kill_target - st.scores[t]) if t == mine else "%s 승리까지 %d킬" % [MatchState.TEAM_NAMES[t], st.kill_target - st.scores[t]], "", 2.2, Kit.ACCENT if t == mine else Kit.DANGER)
			sfx.ui("start", -8.0, 1.2 if t == mine else 0.8)
			return
	if left <= 30:
		_close = true
		hud.say("30초 남았습니다", "", 2.2)


func _show_results() -> void:
	var res := Results.gather(game, _got)
	_clear()
	input.enabled = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	net.finish_match(false)
	menu.visible = false
	_backdrop = Backdrop.new(res.map)
	_backdrop.cast = res.best
	add_child(_backdrop)
	menu.solids = _backdrop.arena.solids
	results = Results.new()
	results.res = res
	results.in_room = net.active()
	_ui.add_child(results)
	results.leave_pressed.connect(leave)
	results.again.connect(_after_results)


func _after_results() -> void:
	if not results.in_room:
		start_match()
	elif net.active():
		_back_to_room()
	else:  # the room was closed meanwhile
		leave()
		menu.show_tab("friends")


func _announce_round() -> void:
	if game.state.mode == "zombie":
		hud.say("좀비 모드", "동료와 함께 %d웨이브를 버티세요 · B로 바리케이드 설치" % MatchState.WAVES)
		return
	if game.state.mode == "tdm":
		hud.say("팀 데스매치", "먼저 %d킬을 달성하는 팀이 승리합니다" % game.state.kill_target)
		return
	var side := ""
	if game.human:
		side = "공격: %s 지점에 폭탄을 설치하세요" % game.attack_site if game.human.team == game.state.attackers else "수비: 폭탄 설치를 막으세요"
	hud.say("%d라운드" % game.state.round_no, side)


func _on_shot(c: Combatant, from: Vector3, to: Vector3, normal: Vector3, surface: String) -> void:
	var w := c.weapon()
	var first := c == view.target
	models[c].on_shot()
	if first:
		view.on_shot()
	if w.def.kind == "gun":
		var muzzle: Vector3 = view.muzzle_pos() if first else models[c].muzzle_pos()
		fx.muzzle(muzzle, (to - from).normalized(), first)
		fx.tracer(muzzle, to)
		if first or c.global_position.distance_squared_to(view.cam.global_position) < 324.0:
			_eject(c, w.id, first)
	if first:
		sfx.ui(w.def.sound, -5.0, randf_range(0.97, 1.03))
	else:
		sfx.at(w.def.sound, from, 5.0)
	if surface != "":
		fx.impact(to, normal, surface)
		if surface != "flesh" and w.def.kind == "gun":
			sfx.at({"wood": "impact_wood", "steel": "impact_steel", "drum": "impact_steel"}.get(surface, "impact"), to, -6.0)


func _on_pellet(c: Combatant, to: Vector3, normal: Vector3, surface: String) -> void:
	if surface != "":
		fx.impact(to, normal, surface)
	fx.tracer(view.muzzle_pos() if c == view.target else models[c].muzzle_pos(), to)


## A spent case jumps out at once, or when the action is worked by hand.
func _eject(c: Combatant, id: String, first: bool) -> void:
	if id == "sniper" or id == "shotgun":
		await get_tree().create_timer(0.55 if id == "sniper" else 0.28, false).timeout
		if game == null or not is_instance_valid(c) or not c.alive or c.weapon().id != id:
			return
	var who: Node = view if first else models[c]
	if who._gun == null or who._gun_id != id:
		return
	fx.casing(who.ejector(), c.velocity, c.global_position.y, id)
	if first:
		await get_tree().create_timer(0.5, false).timeout
		sfx.ui("case", -20.0, randf_range(0.9, 1.15))


func _on_hurt(v: Combatant, a: Combatant, amount: float, zone: String) -> void:
	if a and a != v:
		models[v].on_hurt(v.global_position - a.global_position, zone, amount)
	if game.human == null:
		return
	if v == game.human:
		hud.add_hurt(a.global_position if a else v.global_position)
		sfx.ui("hurt", -4.0)
		view.shake(0.25)
	elif a == game.human:
		hud.add_hit(v.hp <= 0.0)
		hud.note_hit(v, amount)
		sfx.ui("headshot" if zone == "head" else "hit", -6.0)


func _on_killed(v: Combatant, a: Combatant, weapon: String, zone: String) -> void:
	models[v].visible = true
	if v.beast:
		sfx.at("zdie", v.global_position + Vector3.UP * 1.5, -2.0, VOICE.get(v.primary, 1.0))
	models[v].on_death(v.global_position - a.global_position if a and a != v else Vector3.ZERO, zone, weapon in ["grenade", "bomb"])
	if v.primary == "z_boss":
		hud.say("파쇄자 처치", "전원 회복 · 자재 +2", 3.5, Kit.GOOD)
		sfx.ui("win", -7.0)
		sfx.at("roar", v.global_position + Vector3.UP * 2.0, 8.0, 0.7)
	hud.add_kill(v, a, weapon, zone)
	if a and a == game.human and v != a:
		sfx.ui("kill", -6.0, 1.0 + 0.08 * minf(hud.streak - 1, 5))


func _on_sound(c: Combatant, kind: String) -> void:
	var id: String = {"jump": "step", "land": "step", "throw": "knife", "pin": "draw"}.get(kind, kind)
	if id == "snarl":
		sfx.at(id, c.global_position + Vector3.UP * 1.6, 2.0, VOICE.get(c.primary, 1.0))
		return
	var soft := id == "step"
	if soft:
		id = game.arena.step_at(c.global_position)
	if c == view.target:
		sfx.ui(id, -14.0 if soft else -8.0)
	elif kind != "scope" and kind != "empty":
		sfx.at(id, c.global_position, 0.0 if c.team != view.target.team else -8.0)


func _on_grenade(g: Grenade) -> void:
	models[g.thrower].on_throw()
	if g.thrower == view.target:
		view.on_throw()
	var m := GunModel.build("grenade")
	m.get_node("Pin").visible = false
	g.add_child(m)
	g.bounced.connect(func(x): sfx.at("bounce", x.global_position))


func _on_explosion(pos: Vector3, big: bool) -> void:
	fx.explosion(pos, big)
	sfx.at("explosion", pos, 14.0 if big else 8.0, 0.7 if big else 1.0)
	var d := view.cam.global_position.distance_to(pos)
	view.shake(clampf((26.0 if big else 14.0) / maxf(d, 3.0) - 0.6, 0.0, 1.0))


func _on_event(kind: String, data: Dictionary) -> void:
	var mine := game.human.team if game.human else 0
	match kind:
		"live":
			sfx.ui("start", -6.0)
		"round_start":
			if is_instance_valid(_bomb):
				_bomb.queue_free()
			_announce_round()
		"swap":
			hud.say("공수 교대")
		"wave":
			var last: bool = data.n == MatchState.WAVES
			hud.say("마지막 웨이브" if last else "웨이브 %d" % data.n, "파쇄자가 깨어났습니다" if data.n in MatchState.BOSS_WAVES else "거구가 나타났습니다" if data.n == 8 else ("질주자가 섞여 있습니다" if data.n == 3 else "감염자 %d" % data.count), 2.8, Kit.DANGER if data.n in MatchState.BOSS_WAVES else Kit.ROT)
			sfx.ui("wave", 0.0)
		"wave_clear":
			hud.say("웨이브 %d 완료" % data.n, "회복 완료 · 자재 +%d · %d초 뒤 다시 몰려옵니다" % [Game.wave_parts(game.state.squad), int(MatchState.REST_TIME)], 4.0, Kit.GOOD)
			sfx.ui("win", -9.0)
		"bomb_planted":
			_bomb = Node3D.new()
			add_child(_bomb)
			_bomb.position = data.pos
			_bomb.rotation.y = game.bomb_yaw
			_bomb.add_child(GunModel.build("charge"))
			_beep = 0.0
			hud.say("폭탄이 설치되었습니다", "%s 지점 · 35초 뒤 폭발" % data.site)
			sfx.ui("start", -4.0, 0.8)
		"bomb_exploded":
			if is_instance_valid(_bomb):
				_bomb.queue_free()
		"round_end":
			hud.say("라운드 승리" if data.team == mine else "라운드 패배", data.reason, 4.0, Kit.ACCENT if data.team == mine else Kit.DANGER)
			sfx.ui("win" if data.team == mine else "lose", -6.0)
		"match_over":
			input.release_all()
			sfx.ui("win" if data.team == mine else "lose", -4.0)
			_over_t = 3.5
			menu.visible = false
			_got = Career.add_match(game.human, data.team, game.state.scores[0] if game.state.mode == "zombie" else -1, game.state.bosses) if game.human else []
