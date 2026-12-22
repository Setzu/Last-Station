extends SceneTree
func _initialize():
	call_deferred("run")
func snap(key):
	for i in 8: await process_frame
	await RenderingServer.frame_post_draw
	var im=root.get_texture().get_image()
	im.resize(768,432)
	im.save_png(OS.get_environment("PREV")+"/"+key+".png")
func run():
	change_scene_to_file("res://ui/menu.tscn")
	await scene_changed
	await create_timer(1).timeout
	await snap("menu")
	current_scene._choose_difficulty()
	await snap("choice")
	change_scene_to_file("res://game/main.tscn")
	await scene_changed
	await snap("station")
	current_scene._open_loco_dialog()
	await snap("engine")
	quit()
