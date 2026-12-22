extends SceneTree
func _initialize():
	call_deferred("render")

func render():
	var dest=OS.get_environment("ART")
	var img=Image.new()
	img.load_svg_from_string(FileAccess.get_file_as_string("res://assets/ui/title.svg"),3.0)
	img.save_png(dest+"/logo.png")
	var view=SubViewport.new()
	view.size=Vector2i(1920,120)
	view.transparent_bg=true
	root.add_child(view)
	var text=Label.new()
	var face=FontVariation.new()
	face.base_font=ThemeDB.fallback_font
	face.variation_embolden=0.65
	face.spacing_glyph=3
	text.add_theme_font_override("font",face)
	text.add_theme_color_override("font_color",Color("fff1cc"))
	text.add_theme_color_override("font_outline_color",Color("24140c"))
	text.add_theme_constant_override("outline_size",5)
	text.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	text.size=view.size
	view.add_child(text)
	for key in ["START SMALL","FILL YOUR CARGO HOLD","BUILD YOUR ARSENAL","BRAVE THE ELEMENTS","UNLEASH YOUR POWERS","HOLD THE LINE","Wishlist now on Steam"]:
		text.text=key
		text.add_theme_font_size_override("font_size",51 if key.begins_with("Wishlist") else 60)
		view.render_target_update_mode=SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		view.get_texture().get_image().save_png(dest+"/"+key.to_lower().replace(" ","_")+".png")
	quit()
