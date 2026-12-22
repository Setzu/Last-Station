extends SceneTree

var failures := 0

func _initialize():
	if not OS.get_user_data_dir().replace("\\","/").contains("/.vone_test/"):
		quit(2)
		return
	call_deferred("run")

func check(condition: bool, label: String):
	if not condition:
		failures += 1
		printerr("FAIL ",label)

func pick(choice: OptionButton,index: int):
	choice.select(index)
	choice.item_selected.emit(index)

func run():
	var a = root.get_node("AudioSettings")
	await process_frame
	await process_frame
	print("BOOT ",root.size," ",a.quality," ",Engine.max_fps," ",DisplayServer.window_get_vsync_mode())
	if "reload" in OS.get_cmdline_user_args():
		check(root.size == Vector2i(1280,720) and a.quality==1 and Engine.max_fps==60 and not a.vsync,"reload")
		quit(failures)
		return
	change_scene_to_file("res://game/main.tscn")
	await scene_changed
	paused=true
	a.open_options()
	pick(a.quality_choice,0)
	a.dialog.hide()
	a.open_options()
	check(a.quality_choice.selected == a.quality,"cancel changes")
	for index in [1,2,0]:
		pick(a.mode_choice,index)
		check(a.resolution.disabled == (index!=0),"window size availability")
		if index==0:
			for i in a.resolution.item_count:
				if a.resolution.get_item_metadata(i)==Vector2i(1280,720):
					pick(a.resolution,i)
					break
		pick(a.quality_choice,index)
		pick(a.fps_choice,index)
		a.vsync_toggle.button_pressed=index==2
		a.apply_pending()
		for i in 6: await process_frame
		print("MODE ",root.mode," size ",root.size," FPS ",Engine.max_fps," vsync ",DisplayServer.window_get_vsync_mode()," particles ",a.effect_count(100))
		check(root.mode==a.DISPLAY_MODES[index],"mode")
		check(a.effect_count(100)==[35,65,100][index],"density")
		check(Engine.max_fps==a.FPS_LIMITS[index],"fps")
		check(DisplayServer.window_get_vsync_mode()==int(index==2),"vsync")
	check(root.size==Vector2i(1280,720),"size")
	a.load_defaults_pending()
	a.apply_pending()
	check(a.quality==2 and Engine.max_fps==0 and a.vsync,"defaults")
	pick(a.quality_choice,1)
	pick(a.fps_choice,1)
	a.vsync_toggle.button_pressed=false
	for i in a.resolution.item_count:
		if a.resolution.get_item_metadata(i)==Vector2i(1280,720):
			pick(a.resolution,i)
			break
	a.apply_pending()
	a.dialog.hide()
	print("FAILURES ", failures)
	quit(failures)
