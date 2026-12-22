extends SceneTree
func _initialize():
	call_deferred("verify")
func verify():
	if not OS.get_user_data_dir().replace("\\","/").contains("/.vone_test/"):
		quit(2)
		return
	var a=root.get_node("AudioSettings")
	print("BOOT ",a.language)
	a.open_options()
	a._language_buttons.en.pressed.emit()
	a.apply_pending()
	print(tr("Arme : Mitrailleuse"), " / ",tr("Niveau général 4"))
	quit()
