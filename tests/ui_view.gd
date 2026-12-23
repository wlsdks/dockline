extends SceneTree
## Pictures of the shop, the friends tab, the waiting room and the result screen.
## godot --path . --script tests/ui_view.gd -- OUT menu|room|result|horde|boss|works [dock|station]

var main: Main
var out := ""


func snap(n: String) -> void:
	await create_timer(0.35).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/ui_%s.png" % [out, n])


func _initialize() -> void:
	run()


func run() -> void:
	var a := OS.get_cmdline_user_args()
	out = a[0]
	Settings.persist = false
	Settings.primary = "rifle"
	Settings.map = a[2] if a.size() > 2 else "station"
	main = load("res://scenes/main.tscn").instantiate()
	main.min_load = false
	main.input.only_device = 77
	root.add_child(main)
	await create_timer(0.8).timeout
	match a[1]:
		"menu":
			await snap("play")
			main.menu.show_tab("friends")
			await snap("friends")
			Shop.coins = 1450
			for e in [["skin", "skin_dancheong"], ["cross", "cross_wing"], ["badge", "badge_gear"], ["title", "title_gull"]]:
				main.menu._shelf = e[0]
				main.menu._pick = e[1]
				main.menu.show_tab("shop")
				await snap("shop_" + e[0])
			main.menu.show_tab("settings")
			await snap("settings")
		"room":
			main.menu.host_pressed.emit("127.0.0.1")
			while main.room_ui == null:
				await process_frame
			var net := main.net
			net.people[0].name = "갈매기대장"
			for e in [["수달", 1, true, "sniper", "skin_ice", "title_snow"], ["도토리", 0, false, "shotgun", "skin_ember", "title_one"], ["밤바다", 1, true, "smg", "skin_brass", "title_wall"]]:
				net.people.append({seat = net.people.size() + 1, name = e[0], team = e[1], ready = e[2], primary = e[3], skin = e[4], title = e[5], loaded = false})
			net.share()
			await snap("room_host")
			net.set_rule("team_size", 8)
			await snap("room_big")
			net.set_rule("mode", "zombie")
			net.set_rule("team_size", 5)
			await snap("room_horde")
		"horde":
			main.menu.pick_mode()
			await create_timer(0.4).timeout
			await snap("modes")
			main.menu._modes.picked.emit("zombie")
			await snap("play_horde")
			Settings.team_size = 5
			main.min_load = true
			main.start_match(7)
			await create_timer(0.4).timeout
			await snap("load_horde")
			while main._loading:
				await process_frame
			main.min_load = false
			var g := main.game
			g.combatants.map(func(c): c.tough = 1.0 if c.beast else 6.0)
			await create_timer(5.0).timeout
			await snap("h_start")
			g.state.round_no = 5
			g.state.scores[1] = 40
			g._special = 1
			for i in 14:  # look at whoever is nearest
				await create_timer(0.8).timeout
				var near: Combatant = null
				for c in g.combatants:
					if c.beast and c.alive and (near == null or c.global_position.distance_to(g.human.global_position) < near.global_position.distance_to(g.human.global_position)):
						near = c
				if near:
					var d := near.chest_pos() - g.human.eye_pos()
					main.input.yaw = atan2(-d.x, -d.z)
					main.input.pitch = atan2(d.y, Vector2(d.x, d.z).length())
				if i > 5:
					await snap("h_%d" % (i - 6))
			g.state.scores[1] = 1
			for c in g.combatants:
				if c.beast and c.alive:
					c.take_damage(9999, g.human, "rifle", "head")
			await create_timer(0.5).timeout
			await snap("h_clear")
			g.human.tough = 1.0
			g.human.protect_left = 0.0
			for c in g.combatants:
				if c.beast:
					g.human.take_damage(400, c, "z_brute", "body")
					break
			await snap("h_dead")
			g.human.kills = 61
			g.human.headshots = 17
			g.human.weapon_kills = {"rifle": 52, "grenade": 6, "pistol": 3}
			g.state._end_horde(1)
			await create_timer(1.0).timeout
			await snap("h_over")
			while main.results == null:
				await process_frame
			await create_timer(2.4).timeout
			await snap("h_result")
			main.results._buttons.get_child(1).pressed.emit()
			await snap("h_table")
		"boss":
			Settings.mode = "zombie"
			Settings.team_size = 3
			await main.start_match(7)
			var g := main.game
			g.combatants.map(func(c): c.protect_left = 999.0 if not c.beast else 0.0)
			await create_timer(3.5).timeout
			g.state.round_no = 4
			g.state.clock = 0.01
			while g.boss() == null:
				await physics_frame
			var b := g.boss()
			var gone := false
			var got := {}
			var since := Time.get_ticks_msec()
			while got.size() < 6 and Time.get_ticks_msec() - since < 45000:
				await physics_frame
				g.human.protect_left = 9.0
				if not b.alive:
					break
				if not gone:
					gone = true
					b.global_position = g.human.global_position + Vector3(9, 0, 0)
				var d := b.chest_pos() + Vector3.UP * 0.5 - g.human.eye_pos()
				main.input.yaw = atan2(-d.x, -d.z)
				main.input.pitch = atan2(d.y, Vector2(d.x, d.z).length())
				var wait: float = [0.0, 0.8, 0.8, 0.35, 0.8, 1.2][b.stunt]
				if b.stunt != 0 and not got.has(b.stunt) and b.stunt_t > wait:
					got[b.stunt] = true
					await RenderingServer.frame_post_draw
					root.get_texture().get_image().save_png("%s/ui_b_%d.png" % [out, b.stunt])
				if got.has(1) and got.size() > 3 and not got.has(6):
					got[6] = true
			b.hp = 40.0
			await snap("b_low")
			b.take_damage(99999, g.human, "rifle", "body")
			await create_timer(0.7).timeout
			await snap("b_dead")
		"works":
			Settings.mode = "zombie"
			Settings.team_size = 3
			await main.start_match(7)
			var g := main.game
			g.combatants.map(func(c): c.protect_left = 999.0)
			await create_timer(3.4).timeout
			var h := g.human
			var o := Vector3(-14, 0.05, 0)
			h.spawn(o, -PI / 2, 999.0)
			main.input.on_spawn(h)
			for e in [["wall", Vector3(3.2, 0, -1.2), -PI / 2], ["wall", Vector3(3.2, 0, 1.2), -PI / 2], ["turret", Vector3(2.0, 0, -2.6), -PI / 2], ["turret", Vector3(1.6, 0, 2.2), -PI / 2]]:
				g.add_build(e[0], g.builds.size() + 1, Vector3(o.x, 0, o.z) + e[1], e[2])
			g.builds[1].hp = 90.0
			main.input.pitch = -0.12
			await snap("w_calm")
			main.input.build = 1
			main.input.yaw = -PI / 2 + 0.2
			await snap("w_ghost")
			main.input.build = 2
			await snap("w_turret")
			main.input.build = 0
			main.input.yaw = -PI / 2
			for i in 6:
				var z: Combatant = g.combatants[3 + i]
				z.primary = "z_walker"
				z.tough = 5.0
				g._spawn(z, Transform3D(Basis(Vector3.UP, PI / 2), Vector3(o.x + 6.5 + (i % 2), 0.05, -2.5 + i)), 0.0)
			for i in 4:
				await create_timer(0.7).timeout
				await snap("w_fight%d" % i)
		"result":
			Settings.mode = "tdm"
			await main.start_match(4)
			var g := main.game
			g.state.phase = MatchState.Phase.LIVE
			await create_timer(1.0).timeout
			var k: Combatant = g.combatants[6]
			k.protect_left = 0.0
			g.human.protect_left = 0.0
			k.take_damage(74, g.human, "rifle", "body")
			k.global_position = g.human.global_position + Vector3(9, 0, 3)
			g.human.take_damage(200, k, "shotgun", "head")
			for i in 4:
				await snap("dead%d" % i)
			g.state.phase = MatchState.Phase.LIVE
			g.human.skin = "skin_dancheong"
			for e in [["rifle", 13], ["pistol", 3], ["grenade", 2], ["knife", 1]]:
				for i in e[1]:
					var v: Combatant = g.combatants[5 + i % 5]
					v.spawn(v.global_position, 0, 0)
					v.take_damage(200, g.human, e[0], "head" if i % 3 == 0 else "body")
			g.human.shots_fired = 160
			g.human.shots_hit = 61
			g.human.deaths = 7
			g.elapsed = 312.0
			g.state._finish()
			await create_timer(1.0).timeout
			await snap("over")
			while main.results == null:
				await process_frame
			await create_timer(0.35).timeout
			await snap("result_in")
			await create_timer(2.0).timeout
			await snap("result")
			main.results._buttons.get_child(1).pressed.emit()
			await snap("result_table")
	quit()
