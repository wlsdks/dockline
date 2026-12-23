extends SceneTree
## First-person contact sheets: reloads, bolt, knife, grenade, planting.
## godot --path . --script tests/hands_view.gd -- OUT_DIR

class Idle:
	var c
	func command(_dt: float) -> UserCmd: return UserCmd.new()

var main
var me: Combatant
var sheet: Image
var n := 0
var line := ""


func _initialize() -> void:
	_run()


func cell(set_up: Callable) -> void:
	for i in 6:
		set_up.call()
		await process_frame
	line += "%3.0f " % rad_to_deg(main.view.wrist_bend())
	await RenderingServer.frame_post_draw
	var im := root.get_texture().get_image()
	if n in [0, 4, 6]:  # full size for a closer look
		im.save_png("%s/big_%s_%d.png" % [OS.get_cmdline_user_args()[0], me.weapon().id, n])
	im.resize(480, 270, Image.INTERPOLATE_LANCZOS)
	im.convert(Image.FORMAT_RGB8)
	sheet.blit_rect(im, Rect2i(0, 0, 480, 270), Vector2i(n % 4 * 480, n / 4 * 270))
	n += 1


func save(name: String) -> void:
	sheet.save_png("%s/%s.png" % [OS.get_cmdline_user_args()[0], name])
	sheet.fill(Color.BLACK)
	print(name, " wrist bend: ", line)
	line = ""
	n = 0


func hold(slot: int) -> void:
	me.current = slot
	me.draw_left = 0.0
	for i in 12:
		await process_frame


func _run() -> void:
	Settings.persist = false
	Settings.mode = "tdm"
	Settings.primary = "rifle"
	main = load("res://scenes/main.tscn").instantiate()
	main.min_load = false
	root.add_child(main)
	await process_frame
	await main.start_match(9)
	while main.game == null or main.game.paused:
		await process_frame
	for i in 150:
		await process_frame
	me = main.game.human
	main.game.set_physics_process(false)
	sheet = Image.create(1920, 1080, false, Image.FORMAT_RGB8)
	var v: PlayerView = main.view
	for id in ["rifle", "smg", "shotgun", "sniper", "pistol"]:
		if id != "pistol":
			me.primary = id
		me.spawn(Vector3(-20.5, 0.05, -2.0), -PI / 2, 0)
		main.input.on_spawn(me)
		await hold(1 if id == "pistol" else 0)
		var w := me.weapon()
		for u in [0.0, 0.08, 0.17, 0.36, 0.49, 0.57, 0.70, 0.76]:
			await cell(func(): w.reload_left = (1.0 - u) * w.def.reload if u > 0.0 else 0.0)
		w.reload_left = 0.0
		if id == "smg" or id == "pistol":
			await save("fp_reload_" + id)
	me.primary = "sniper"
	me.spawn(Vector3(-20.5, 0.05, -2.0), -PI / 2, 0)
	main.input.on_spawn(me)
	await hold(0)
	for t in [0.33, 0.45, 0.58, 0.75]:
		await cell(func(): v._shot_t = t)
	v._shot_t = 9.0
	await hold(2)
	for t in [0.05, 0.12, 0.18, 0.28]:
		await cell(func():
			v._swing_n = 0
			v._swing_t = t)
	await hold(3)
	for t in [0.0, 0.12, 0.2, 0.4]:
		await cell(func(): me.throw_t = t)
	me.throw_t = -1.0
	for t in [0.04, 0.10, 0.17, 0.28]:
		await cell(func(): v._throw_t = t)
	await save("fp_actions")
	v._throw_t = 9.0
	await hold(0)
	for task in ["plant", "defuse"]:
		for t in ([0.03, 0.2, 0.31, 0.5, 0.66, 0.8, 0.9, 0.99] if task == "plant" else [0.05, 0.3, 0.6, 0.9]):
			await cell(func():
				me.busy = true
				me.task = task
				me.task_t = t
				v._work_k = 1.0)
	me.busy = false
	await save("fp_work")
	main.queue_free()
	await process_frame
	quit()
