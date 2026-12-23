extends SceneTree
## How long bots need to kill a strafing player who does not shoot back.
## godot --headless --path . --fixed-fps 60 --script tests/duel.gd

class Strafer:
	var t := 0.0
	var yaw := 0.0
	func make_cmd(dt: float) -> UserCmd:
		t += dt
		var c := UserCmd.new()
		c.yaw = yaw
		c.move = Vector2(1.0 if fmod(t, 1.1) < 0.55 else -1.0, 0)
		return c

class Idle:
	func make_cmd(_dt: float) -> UserCmd:
		return UserCmd.new()


func _initialize() -> void:
	_run()


func _run() -> void:
	await process_frame
	for level in 3:
		for setup in [[6.0, 1], [14.0, 1], [14.0, 3]]:
			var g := Game.new()
			root.add_child(g)
			g.setup("tdm", 5, level, Strafer.new(), 77)
			g.start()
			while not g.nav_ready() or not g.state.is_live():
				await physics_frame
			var me := g.human
			var brains := g.brains.duplicate()
			for c in g.combatants:
				if c != me and c.team == me.team:
					g.controllers[c] = Idle.new()
			var times: Array[float] = []
			for rep in 14:
				g.state.clock = 400.0
				var n := 0
				for b: BotBrain in brains:
					var c := b.c
					if c.team == me.team:
						c.spawn(Vector3(-28, 0.05, -4.0 + b.role * 2.0), 0, 0)
					elif n < setup[1]:
						c.primary = "rifle"
						c.spawn(Vector3(-20.5 + setup[0], 0.05, -2.0 + (n - (setup[1] - 1) * 0.5) * 1.1), PI / 2, 0)
						b._was_alive = false
						n += 1
					else:
						c.alive = false
						c.respawn_left = 999.0
						c._set_solid(false)
				me.spawn(Vector3(-20.5, 0.05, -2.0), -PI / 2, 0)
				g.controllers[me].yaw = -PI / 2
				var t := 0
				while me.alive and t < 60 * 12:
					await physics_frame
					t += 1
				times.append(t / 60.0)
				me.respawn_left = 999.0
			times.sort()
			print("%s  %2dm  bots %d  median %.2fs  fastest %.2fs  slowest %.2fs" % [BotBrain.SKILLS[level].name, setup[0], setup[1], times[7], times[0], times[-1]])
			g.free()
			await process_frame
	quit()
