extends SceneTree
func _initialize():
	call_deferred("run")
func snap(key):
	for i in 8: await process_frame
	await RenderingServer.frame_post_draw
	var im=root.get_texture().get_image()
	im.resize(900,506)
	im.save_png(OS.get_environment("PREV")+"/"+key+".png")
func run():
	if not OS.get_user_data_dir().replace("\\","/").contains("/.vone_test/"):
		quit(2)
		return
	var a=root.get_node("AudioSettings")
	print("BOOT ",a.language)
	change_scene_to_file("res://ui/menu.tscn")
	await scene_changed
	a.open_options()
	for code in ["fr","en"]:
		var b=a._language_buttons[code]
		b.button_pressed=true
		b.pressed.emit()
		a.apply_pending()
		await snap("flags_"+code)
		print(code," ",tr("Ressources : 30 / 200")," ",tr("Canada   •   Gare commerciale")," ",tr("Mitrailleuse : dégâts 30 — 2.00 tirs/s — portée 400 px"))
	a.dialog.hide()
	change_scene_to_file("res://game/main.tscn")
	await scene_changed
	current_scene._open_loco_dialog()
	await snap("flags_engine")
	paused=true
	a.open_options()
	a._language_buttons.fr.pressed.emit()
	a.apply_pending()
	a.dialog.hide()
	await snap("flags_back")
	print("PAUSED ",paused, " ",tr("Ressources : 30 / 200"))
	quit()

