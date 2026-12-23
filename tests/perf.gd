extends SceneTree
## Frame-time check on the real renderer. Run alone, nothing else busy.
## godot --path . --disable-vsync --resolution 1920x1080 --script tests/perf.gd [-- station] [off:FEATURE ...]

func _initialize() -> void:
	_run()


func _run() -> void:
	Settings.persist = false
	Settings.team_size = 5
	Settings.mode = "zombie" if "zombie" in OS.get_cmdline_user_args() else "tdm"
	Settings.map = "station" if "station" in OS.get_cmdline_user_args() else "dock"
	var main: Main = load("res://scenes/main.tscn").instantiate()
	main.spectate = true
	root.add_child(main)
	for i in 5:
		await process_frame
	var t0 := Time.get_ticks_usec()
	await main.start_match(42)
	print("briefing took %.0f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	if Settings.mode == "zombie":  # the thick of a late wave
		main.game.state.round_no = 9
		main.game.state.scores[1] = 200
		main.game._boss_due = true
	var we: WorldEnvironment = main.game.arena.find_children("*", "WorldEnvironment", true, false)[0]
	for a in OS.get_cmdline_user_args():
		match a:
			"off:ssao": we.environment.ssao_enabled = false
			"off:glow": we.environment.glow_enabled = false
			"off:hud": main.hud.visible = false
			"off:msaa": root.msaa_3d = Viewport.MSAA_DISABLED
			"off:shadow": main.game.arena.find_children("*", "DirectionalLight3D", true, false)[0].shadow_enabled = false
			"off:sky": we.environment.background_mode = Environment.BG_COLOR
			"off:models":
				for c in main.models: main.models[c].process_mode = Node.PROCESS_MODE_DISABLED
			"off:sim": main.game.paused = true
	var ms: Array[float] = []
	# what each slow frame was made of
	var vp := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var events: Array[String] = []
	main.game.shot.connect(func(_a, _b, _c, _d, _e): events.append("shot"))
	main.game.hurt.connect(func(_a, _b, _c, _d): events.append("hurt"))
	var slow: Array[String] = []
	var last := Time.get_ticks_usec()
	var end := last + 12_000_000
	var phys := 0.0
	var proc := 0.0
	while last < end:
		await process_frame
		var now := Time.get_ticks_usec()
		ms.append((now - last) / 1000.0)
		last = now
		if ms.size() > 60 and ms[-1] > 25.0 and slow.size() < 12:
			slow.append("  %.0f ms: script %.1f physics %.1f render-cpu %.1f gpu %.1f  %s" % [ms[-1], Performance.get_monitor(Performance.TIME_PROCESS) * 1000, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000, RenderingServer.viewport_get_measured_render_time_cpu(vp), RenderingServer.viewport_get_measured_render_time_gpu(vp), events])
		events.clear()
		phys = maxf(phys, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000)
		proc = maxf(proc, Performance.get_monitor(Performance.TIME_PROCESS) * 1000)
	var early := ms.slice(0, 60).max() as float
	ms = ms.slice(60)
	ms.sort()
	var sum := 0.0
	for m in ms:
		sum += m
	print("%s: avg %.1f fps, p50 %.1f ms, p99 %.1f ms, worst %.1f ms, over 33ms: %d, first 60 worst %.1f | physics max %.1f process max %.1f draws %d" % [OS.get_cmdline_user_args(), 1000.0 * ms.size() / sum, ms[ms.size() / 2], ms[int(ms.size() * 0.99)], ms[-1], ms.filter(func(x): return x > 33).size(), early, phys, proc, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	print("\n".join(slow))
	quit()
