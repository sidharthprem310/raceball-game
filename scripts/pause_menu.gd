class_name PauseMenu
extends CanvasLayer
## Full-featured tabbed Pause Menu (works while SceneTree is paused):
## Main | Graphics | Audio | Display | Controls | Multiplayer | Garage (Car Config & Upgrades)

signal resume_requested
signal new_game_requested
signal mode_restart_requested(mode_name: String)

var _arena: Node
var _network: NetworkManager
var _sound: SoundManager

var _backdrop: ColorRect
var _panel: PanelContainer
var _tab_buttons: Dictionary = {}
var _tab_pages: Dictionary = {}
var _active_tab: String = "main"

# Live rebinding state
var _rebinding_action: String = ""
var _bind_buttons: Dictionary = {}

# Dynamic status/progress refs
var _net_status_label: Label
var _ip_input: LineEdit
var _port_input: LineEdit
var _points_label: Label
var _upgrade_labels: Dictionary = {}
var _upgrade_btns: Dictionary = {}
var _ach_list: VBoxContainer
var _save_feedback: Label

var _style_panel: StyleBoxFlat
var _style_btn: StyleBoxFlat
var _style_btn_active: StyleBoxFlat


func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_init_styles()
	_build_ui()
	_show_tab("main")


func bind_dependencies(arena: Node, network: NetworkManager, sound: SoundManager) -> void:
	_arena = arena
	_network = network
	_sound = sound
	if _network != null:
		_network.status_changed.connect(_on_network_status_changed)
	GameSettings.progress_changed.connect(_on_progress_changed)
	_refresh_upgrades_ui()


func open_menu(tab_name: String = "main") -> void:
	visible = true
	get_tree().paused = true
	_rebinding_action = ""
	_refresh_all_bind_buttons()
	_refresh_upgrades_ui()
	_show_tab(tab_name)
	if _sound != null:
		_sound.play_click()


func close_menu() -> void:
	_rebinding_action = ""
	visible = false
	get_tree().paused = false
	if _sound != null:
		_sound.play_click()
	resume_requested.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return

	if _rebinding_action != "":
		if event is InputEventKey and event.pressed and not event.echo:
			var k := event as InputEventKey
			if k.keycode == KEY_ESCAPE:
				_rebinding_action = ""
			else:
				var ev := InputEventKey.new()
				ev.keycode = k.keycode
				GameSettings.rebind_action_event(_rebinding_action, ev)
				_rebinding_action = ""
			_refresh_all_bind_buttons()
			get_viewport().set_input_as_handled()
			return
		elif event is InputEventJoypadButton and event.pressed:
			var jb := event as InputEventJoypadButton
			var evj := InputEventJoypadButton.new()
			evj.button_index = jb.button_index
			GameSettings.rebind_action_event(_rebinding_action, evj)
			_rebinding_action = ""
			_refresh_all_bind_buttons()
			get_viewport().set_input_as_handled()
			return

	if event.is_action_pressed("pause_menu"):
		close_menu()
		get_viewport().set_input_as_handled()


func _init_styles() -> void:
	_style_panel = StyleBoxFlat.new()
	_style_panel.bg_color = Color(0.06, 0.10, 0.17, 0.94)
	_style_panel.border_color = Color(0.24, 0.56, 0.96, 0.65)
	_style_panel.set_border_width_all(2)
	_style_panel.set_corner_radius_all(14)

	_style_btn = StyleBoxFlat.new()
	_style_btn.bg_color = Color(0.11, 0.17, 0.27, 0.92)
	_style_btn.set_corner_radius_all(8)
	_style_btn.content_margin_left = 12
	_style_btn.content_margin_right = 12
	_style_btn.content_margin_top = 8
	_style_btn.content_margin_bottom = 8

	_style_btn_active = StyleBoxFlat.new()
	_style_btn_active.bg_color = Color(0.18, 0.48, 0.92, 1.0)
	_style_btn_active.set_corner_radius_all(8)
	_style_btn_active.content_margin_left = 12
	_style_btn_active.content_margin_right = 12
	_style_btn_active.content_margin_top = 8
	_style_btn_active.content_margin_bottom = 8


func _build_ui() -> void:
	_backdrop = ColorRect.new()
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.02, 0.04, 0.08, 0.66)
	add_child(_backdrop)

	var center := MarginContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.add_theme_constant_override("margin_left", 40)
	center.add_theme_constant_override("margin_right", 40)
	center.add_theme_constant_override("margin_top", 28)
	center.add_theme_constant_override("margin_bottom", 28)
	add_child(center)

	_panel = PanelContainer.new()
	_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_panel.add_theme_stylebox_override("panel", _style_panel)
	center.add_child(_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	_panel.add_child(margin)

	var root_hbox := HBoxContainer.new()
	root_hbox.add_theme_constant_override("separation", 18)
	margin.add_child(root_hbox)

	# Left sidebar navigation
	var sidebar := VBoxContainer.new()
	sidebar.custom_minimum_size = Vector2(190, 0)
	sidebar.add_theme_constant_override("separation", 8)
	root_hbox.add_child(sidebar)

	var title := Label.new()
	title.text = "RACEBALL"
	title.add_theme_font_size_override("font_size", 24)
	title.modulate = Color(0.32, 0.72, 1.0)
	sidebar.add_child(title)

	var sub := Label.new()
	sub.text = "PAUSE & SETTINGS"
	sub.add_theme_font_size_override("font_size", 11)
	sub.modulate = Color(0.65, 0.75, 0.88)
	sidebar.add_child(sub)

	var sep := HSeparator.new()
	sidebar.add_child(sep)

	var tabs: Array[Array] = [
		["main", "Pause Menu"],
		["garage", "Car & Upgrades"],
		["achievements", "Achievements"],
		["multiplayer", "Multiplayer"],
		["graphics", "Graphics"],
		["audio", "Audio"],
		["display", "Display"],
		["controls", "Controls"],
	]
	for item: Array in tabs:
		var id: String = str(item[0])
		var label_text: String = str(item[1])
		var btn := Button.new()
		btn.text = label_text
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_stylebox_override("normal", _style_btn)
		btn.pressed.connect(func() -> void:
			if _sound != null:
				_sound.play_click()
			_show_tab(id)
		)
		sidebar.add_child(btn)
		_tab_buttons[id] = btn

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sidebar.add_child(spacer)

	var resume_side := _make_primary_button("Resume Match")
	resume_side.pressed.connect(close_menu)
	sidebar.add_child(resume_side)

	# Right scrollable content area
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_hbox.add_child(scroll)

	var content_holder := VBoxContainer.new()
	content_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content_holder)

	_tab_pages["main"] = _build_main_page()
	_tab_pages["graphics"] = _build_graphics_page()
	_tab_pages["audio"] = _build_audio_page()
	_tab_pages["display"] = _build_display_page()
	_tab_pages["controls"] = _build_controls_page()
	_tab_pages["multiplayer"] = _build_multiplayer_page()
	_tab_pages["garage"] = _build_garage_page()
	_tab_pages["achievements"] = _build_achievements_page()

	for k: String in _tab_pages.keys():
		var page: Control = _tab_pages[k]
		page.visible = false
		content_holder.add_child(page)


func _show_tab(tab_id: String) -> void:
	_active_tab = tab_id
	for k: String in _tab_pages.keys():
		var page: Control = _tab_pages[k]
		page.visible = (k == tab_id)
	for k: String in _tab_buttons.keys():
		var btn: Button = _tab_buttons[k]
		btn.add_theme_stylebox_override("normal", _style_btn_active if k == tab_id else _style_btn)
	if tab_id == "achievements":
		_refresh_achievements_ui()


func _make_page_vbox(heading: String) -> VBoxContainer:
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 10)
	var h := Label.new()
	h.text = heading
	h.add_theme_font_size_override("font_size", 22)
	vb.add_child(h)
	vb.add_child(HSeparator.new())
	return vb


func _make_primary_button(txt: String) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", _style_btn_active)
	return b


func _make_std_button(txt: String) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", _style_btn)
	return b


func _add_slider_row(parent: Control, label_text: String, min_v: float, max_v: float, step_v: float, init_v: float, fmt: String, on_change: Callable) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(210, 0)
	row.add_child(lbl)
	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step_v
	slider.value = init_v
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(slider)
	var val_lbl := Label.new()
	val_lbl.custom_minimum_size = Vector2(68, 0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val_lbl.text = fmt % init_v
	row.add_child(val_lbl)
	slider.value_changed.connect(func(v: float) -> void:
		val_lbl.text = fmt % v
		on_change.call(v)
	)
	parent.add_child(row)
	return slider


func _add_toggle_row(parent: Control, label_text: String, init_v: bool, on_change: Callable) -> CheckButton:
	var cb := CheckButton.new()
	cb.text = label_text
	cb.button_pressed = init_v
	cb.focus_mode = Control.FOCUS_NONE
	cb.toggled.connect(func(v: bool) -> void:
		on_change.call(v)
	)
	parent.add_child(cb)
	return cb


func _add_option_row(parent: Control, label_text: String, options: Array[String], init_idx: int, on_change: Callable) -> OptionButton:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(210, 0)
	row.add_child(lbl)
	var opt := OptionButton.new()
	opt.focus_mode = Control.FOCUS_NONE
	for o: String in options:
		opt.add_item(o)
	opt.selected = clampi(init_idx, 0, options.size() - 1)
	opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt.item_selected.connect(func(idx: int) -> void:
		on_change.call(idx)
	)
	row.add_child(opt)
	parent.add_child(row)
	return opt


func _build_main_page() -> Control:
	var vb := _make_page_vbox("Paused")
	var btn_resume := _make_primary_button("Resume")
	btn_resume.custom_minimum_size = Vector2(0, 44)
	btn_resume.pressed.connect(close_menu)
	vb.add_child(btn_resume)

	var btn_new := _make_std_button("Restart Game (0-0 / 5:00)")
	btn_new.custom_minimum_size = Vector2(0, 42)
	btn_new.pressed.connect(func() -> void:
		close_menu()
		new_game_requested.emit()
	)
	vb.add_child(btn_new)

	var btn_save := _make_std_button("Quick Save Progress (Slot 1)")
	btn_save.custom_minimum_size = Vector2(0, 40)
	btn_save.pressed.connect(func() -> void:
		GameSettings.save_all()
		GameSettings.save_to_slot(1)
		if _save_feedback != null:
			_save_feedback.text = "Progress saved to Auto-Save & Slot 1!"
			_save_feedback.visible = true
	)
	vb.add_child(btn_save)

	_save_feedback = Label.new()
	_save_feedback.visible = false
	_save_feedback.modulate = Color(0.42, 1.0, 0.58)
	vb.add_child(_save_feedback)

	var btn_garage := _make_std_button("Car Configuration & Upgrades")
	btn_garage.custom_minimum_size = Vector2(0, 40)
	btn_garage.pressed.connect(func() -> void: _show_tab("garage"))
	vb.add_child(btn_garage)

	var btn_ach := _make_std_button("Achievements")
	btn_ach.custom_minimum_size = Vector2(0, 40)
	btn_ach.pressed.connect(func() -> void: _show_tab("achievements"))
	vb.add_child(btn_ach)

	var btn_mp := _make_std_button("Multiplayer & Game Modes")
	btn_mp.custom_minimum_size = Vector2(0, 40)
	btn_mp.pressed.connect(func() -> void: _show_tab("multiplayer"))
	vb.add_child(btn_mp)

	var btn_gfx := _make_std_button("Settings (Graphics / Audio / Display / Controls)")
	btn_gfx.custom_minimum_size = Vector2(0, 40)
	btn_gfx.pressed.connect(func() -> void: _show_tab("graphics"))
	vb.add_child(btn_gfx)

	var btn_home := _make_std_button("Return to Home Screen")
	btn_home.custom_minimum_size = Vector2(0, 42)
	btn_home.modulate = Color(1.0, 0.85, 0.55)
	btn_home.pressed.connect(func() -> void:
		GameSettings.save_all()
		GameSettings.spectate_mode = false
		GameSettings.spectate_invisible = false
		if _network != null:
			_network.disconnect_session()
		get_tree().paused = false
		get_tree().change_scene_to_file("res://scenes/home_screen.tscn")
	)
	vb.add_child(btn_home)

	vb.add_child(HSeparator.new())
	var tips := Label.new()
	tips.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tips.modulate = Color(0.75, 0.84, 0.96)
	tips.text = "Quick Tips:\n• P1: WASD / Triggers + Stick • Space/A: Jump & Flip • Shift/B/RB: Boost • Ctrl/Q/LB: Drift / Air Roll\n• Camera: F/Y: Ball Cam • V/R3: FPP/TPP View • I/J/K/L / Right Stick / RMB Drag / Touch Drag: Look • N/MMB: Recenter\n• Local 2P (Orange): Arrow Keys • Enter: Jump • Slash (/): Boost • Period (.): Drift"
	vb.add_child(tips)

	if not OS.has_feature("web"):
		var btn_quit := _make_std_button("Quit Game")
		btn_quit.pressed.connect(func() -> void: get_tree().quit())
		vb.add_child(btn_quit)
	return vb


func _build_achievements_page() -> Control:
	var vb := _make_page_vbox("Achievements")
	_ach_list = VBoxContainer.new()
	_ach_list.add_theme_constant_override("separation", 6)
	vb.add_child(_ach_list)
	_refresh_achievements_ui()
	return vb


func _refresh_achievements_ui() -> void:
	if _ach_list == null:
		return
	for c: Node in _ach_list.get_children():
		_ach_list.remove_child(c)
		c.queue_free()
	for ach: Dictionary in GameSettings.ACHIEVEMENTS:
		var aid: String = str(ach["id"])
		var unlocked: bool = bool(GameSettings.unlocked_achievements.get(aid, false))
		var cur: float = GameSettings.get_stat_progress_value(str(ach["stat"]))
		var tgt: float = float(ach["target"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var tag := Label.new()
		tag.text = "[DONE]" if unlocked else "[    ]"
		tag.custom_minimum_size = Vector2(64, 0)
		tag.modulate = Color(0.38, 1.0, 0.56) if unlocked else Color(0.62, 0.70, 0.80)
		row.add_child(tag)
		var txt := Label.new()
		txt.text = "%s — %s (%d/%d) [+%d pt]" % [str(ach["title"]), str(ach["desc"]), mini(int(cur), int(tgt)), int(tgt), int(ach["reward_pts"])]
		txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(txt)
		_ach_list.add_child(row)


func _build_graphics_page() -> Control:
	var vb := _make_page_vbox("Graphics Settings")
	_add_option_row(vb, "Quality Preset", ["Low (Mobile Fast)", "Medium", "High", "Ultra"], int(GameSettings.graphics["quality"]), func(idx: int) -> void:
		GameSettings.apply_quality_preset(idx)
	)
	_add_toggle_row(vb, "Glow / Bloom Effects", bool(GameSettings.graphics["glow"]), func(v: bool) -> void:
		GameSettings.graphics["glow"] = v
		GameSettings.apply_graphics()
		GameSettings.save_all()
	)
	_add_toggle_row(vb, "Directional Shadows", bool(GameSettings.graphics["shadows"]), func(v: bool) -> void:
		GameSettings.graphics["shadows"] = v
		GameSettings.apply_graphics()
		GameSettings.save_all()
	)
	_add_option_row(vb, "3D Anti-Aliasing (MSAA)", ["Off", "2x", "4x"], int(GameSettings.graphics["msaa"]), func(idx: int) -> void:
		GameSettings.graphics["msaa"] = idx
		GameSettings.apply_graphics()
		GameSettings.save_all()
	)
	_add_slider_row(vb, "Render Scale", 0.5, 1.0, 0.05, float(GameSettings.graphics["render_scale"]), "%.2fx", func(v: float) -> void:
		GameSettings.graphics["render_scale"] = v
		GameSettings.apply_graphics()
		GameSettings.save_all()
	)
	var fps_opts: Array[String] = ["Unlimited", "30 FPS", "60 FPS", "120 FPS"]
	var cur_fps: int = int(GameSettings.graphics["fps_limit"])
	var fps_idx: int = 0 if cur_fps == 0 else (1 if cur_fps == 30 else (2 if cur_fps == 60 else 3))
	_add_option_row(vb, "FPS Limit", fps_opts, fps_idx, func(idx: int) -> void:
		var vals: Array[int] = [0, 30, 60, 120]
		GameSettings.graphics["fps_limit"] = vals[idx]
		GameSettings.apply_graphics()
		GameSettings.save_all()
	)
	return vb


func _build_audio_page() -> Control:
	var vb := _make_page_vbox("Audio Settings")
	_add_toggle_row(vb, "Mute All Audio", bool(GameSettings.audio["muted"]), func(v: bool) -> void:
		GameSettings.audio["muted"] = v
		GameSettings.apply_audio()
		GameSettings.save_all()
	)
	_add_slider_row(vb, "Master Volume", 0.0, 1.0, 0.05, float(GameSettings.audio["master"]), "%.0f%%", func(v: float) -> void:
		GameSettings.audio["master"] = v
		GameSettings.apply_audio()
		GameSettings.save_all()
	)
	_add_slider_row(vb, "SFX Volume (Hits/Boost/Jump)", 0.0, 1.0, 0.05, float(GameSettings.audio["sfx"]), "%.0f%%", func(v: float) -> void:
		GameSettings.audio["sfx"] = v
		GameSettings.save_all()
	)
	_add_slider_row(vb, "Engine Volume", 0.0, 1.0, 0.05, float(GameSettings.audio["engine"]), "%.0f%%", func(v: float) -> void:
		GameSettings.audio["engine"] = v
		GameSettings.save_all()
	)
	_add_slider_row(vb, "Crowd & Goal Horn Volume", 0.0, 1.0, 0.05, float(GameSettings.audio["crowd"]), "%.0f%%", func(v: float) -> void:
		GameSettings.audio["crowd"] = v
		GameSettings.save_all()
	)
	var test_btn := _make_std_button("Test Goal Horn SFX")
	test_btn.pressed.connect(func() -> void:
		if _sound != null:
			_sound.play_goal()
	)
	vb.add_child(test_btn)
	return vb


func _build_display_page() -> Control:
	var vb := _make_page_vbox("Display Settings")
	var res_labels: Array[String] = []
	for rp: Dictionary in GameSettings.RESOLUTION_PRESETS:
		res_labels.append(str(rp["label"]))
	var is_mob: bool = OS.has_feature("mobile")
	var res_opt := _add_option_row(vb, "Game Resolution", res_labels, int(GameSettings.display.get("resolution_idx", 3)), func(idx: int) -> void:
		GameSettings.display["resolution_idx"] = idx
		GameSettings.apply_display()
		GameSettings.save_all()
	)
	res_opt.disabled = is_mob or (int(GameSettings.display.get("window_mode", 0)) != 0)
	var mode_opt := _add_option_row(vb, "Display Mode", ["Windowed", "Borderless", "Fullscreen"], int(GameSettings.display["window_mode"]), func(idx: int) -> void:
		GameSettings.display["window_mode"] = idx
		res_opt.disabled = is_mob or (idx != 0)
		GameSettings.apply_display()
		GameSettings.save_all()
	)
	mode_opt.disabled = is_mob
	_add_toggle_row(vb, "VSync", bool(GameSettings.display["vsync"]), func(v: bool) -> void:
		GameSettings.display["vsync"] = v
		GameSettings.apply_display()
		GameSettings.save_all()
	)
	_add_toggle_row(vb, "Show FPS Counter", bool(GameSettings.display["show_fps"]), func(v: bool) -> void:
		GameSettings.display["show_fps"] = v
		GameSettings.settings_changed.emit()
		GameSettings.save_all()
	)
	_add_toggle_row(vb, "Camera Shake on Hits & Goals", bool(GameSettings.display["camera_shake"]), func(v: bool) -> void:
		GameSettings.display["camera_shake"] = v
		GameSettings.save_all()
	)
	_add_slider_row(vb, "Camera Base FOV", 60.0, 100.0, 1.0, float(GameSettings.display["fov"]), "%.0f deg", func(v: float) -> void:
		GameSettings.display["fov"] = v
		GameSettings.save_all()
	)
	return vb


func _build_controls_page() -> Control:
	var vb := _make_page_vbox("Control Configuration")
	_add_option_row(vb, "Touch Controls Overlay", ["Auto (Hide on Gamepad)", "Always On", "Always Off"], int(GameSettings.controls["touch_mode"]), func(idx: int) -> void:
		GameSettings.controls["touch_mode"] = idx
		GameSettings.settings_changed.emit()
		GameSettings.save_all()
	)
	_add_slider_row(vb, "Steering Sensitivity", 0.5, 2.0, 0.05, float(GameSettings.controls.get("steer_sensitivity", 1.10)), "%.2fx", func(v: float) -> void:
		GameSettings.controls["steer_sensitivity"] = v
		GameSettings.car_config_changed.emit()
		GameSettings.save_all()
	)
	_add_slider_row(vb, "Camera Sensitivity", 0.5, 2.0, 0.05, float(GameSettings.controls.get("camera_sensitivity", 1.0)), "%.2fx", func(v: float) -> void:
		GameSettings.controls["camera_sensitivity"] = v
		GameSettings.save_all()
	)
	_add_slider_row(vb, "Air Control Sensitivity", 0.5, 2.0, 0.05, float(GameSettings.controls.get("air_sensitivity", 1.05)), "%.2fx", func(v: float) -> void:
		GameSettings.controls["air_sensitivity"] = v
		GameSettings.car_config_changed.emit()
		GameSettings.save_all()
	)
	_add_slider_row(vb, "Stick / Input Deadzone", 0.04, 0.35, 0.01, float(GameSettings.controls.get("deadzone", 0.14)), "%.2f", func(v: float) -> void:
		GameSettings.controls["deadzone"] = v
		GameSettings.save_all()
	)
	vb.add_child(HSeparator.new())
	var hint := Label.new()
	hint.text = "Click an action button below, then press any Keyboard key or Gamepad button to rebind (Esc cancels):"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.modulate = Color(0.75, 0.86, 1.0)
	vb.add_child(hint)

	for action_name: String in GameSettings.REBINDABLE_ACTIONS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var lbl := Label.new()
		lbl.text = action_name.capitalize().replace("_", " ")
		lbl.custom_minimum_size = Vector2(210, 0)
		row.add_child(lbl)
		var btn := _make_std_button(GameSettings.get_action_binding_text(action_name))
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.pressed.connect(func() -> void:
			_rebinding_action = action_name
			_refresh_all_bind_buttons()
		)
		row.add_child(btn)
		_bind_buttons[action_name] = btn
		vb.add_child(row)

	var reset_btn := _make_std_button("Reset Controls to Default")
	reset_btn.pressed.connect(func() -> void:
		GameSettings.reset_controls_to_default()
		_refresh_all_bind_buttons()
	)
	vb.add_child(reset_btn)
	return vb


func _refresh_all_bind_buttons() -> void:
	for action_name: String in _bind_buttons.keys():
		var btn: Button = _bind_buttons[action_name]
		if _rebinding_action == action_name:
			btn.text = "Press key or gamepad button..."
			btn.add_theme_stylebox_override("normal", _style_btn_active)
		else:
			btn.text = GameSettings.get_action_binding_text(action_name)
			btn.add_theme_stylebox_override("normal", _style_btn)


func _build_multiplayer_page() -> Control:
	var vb := _make_page_vbox("Multiplayer & Match Modes")
	var ban_note := Label.new()
	ban_note.text = "Anti-Bot Shield ACTIVE: AI bots are strictly banned in multiplayer rooms. Private rooms verify PINs via SHA-256 challenge-response (3 wrong tries = 5 min IP ban)."
	ban_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ban_note.modulate = Color(0.42, 1.0, 0.58)
	ban_note.add_theme_font_size_override("font_size", 12)
	vb.add_child(ban_note)

	var modes_grid := HBoxContainer.new()
	modes_grid.add_theme_constant_override("separation", 10)
	var btn_free := _make_std_button("Solo Free Play")
	btn_free.pressed.connect(func() -> void: _switch_mode("free_play"))
	var btn_ai := _make_primary_button("Offline: %dv%d vs AI" % [GameSettings.mp_team_size, GameSettings.mp_team_size])
	btn_ai.pressed.connect(func() -> void: _switch_mode("vs_ai"))
	var btn_local := _make_std_button("Local 2P (Shared KB)")
	btn_local.pressed.connect(func() -> void: _switch_mode("local_2p"))
	modes_grid.add_child(btn_free)
	modes_grid.add_child(btn_ai)
	modes_grid.add_child(btn_local)
	vb.add_child(modes_grid)

	_add_option_row(vb, "Offline AI Difficulty", ["Easy", "Normal", "Pro"], GameSettings.ai_difficulty, func(idx: int) -> void:
		GameSettings.set_game_mode(GameSettings.game_mode, idx)
		GameSettings.save_all()
	)
	var ts_labels: Array[String] = ["1v1", "2v2", "3v3", "5v5", "7v7"]
	var cur_ts_idx: int = maxi(GameSettings.TEAM_SIZE_OPTIONS.find(GameSettings.mp_team_size), 0)
	_add_option_row(vb, "Team Size (per side)", ts_labels, cur_ts_idx, func(idx: int) -> void:
		GameSettings.mp_team_size = GameSettings.TEAM_SIZE_OPTIONS[idx]
		GameSettings.save_all()
	)
	_add_option_row(vb, "Field Size", GameSettings.FIELD_MODE_LABELS, GameSettings.mp_field_mode, func(idx: int) -> void:
		GameSettings.mp_field_mode = idx
		GameSettings.save_all()
	)
	_add_option_row(vb, "Audience Density", GameSettings.CROWD_DENSITY_LABELS, GameSettings.mp_crowd_density, func(idx: int) -> void:
		GameSettings.mp_crowd_density = idx
		GameSettings.save_all()
	)
	_add_option_row(vb, "Football Role [1/2/3]", GameSettings.PLAYER_ROLE_LABELS, GameSettings.mp_player_role, func(idx: int) -> void:
		GameSettings.mp_player_role = idx
		GameSettings.save_all()
	)

	vb.add_child(HSeparator.new())
	var lan_title := Label.new()
	lan_title.text = "LAN Multiplayer (Human PvP %dv%d — No Bots Allowed)" % [GameSettings.mp_team_size, GameSettings.mp_team_size]
	lan_title.add_theme_font_size_override("font_size", 17)
	vb.add_child(lan_title)

	var room_row := HBoxContainer.new()
	room_row.add_theme_constant_override("separation", 8)
	var rname_edit := LineEdit.new()
	rname_edit.text = NetworkManager.s_room_name
	rname_edit.placeholder_text = "Room Name"
	rname_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	room_row.add_child(rname_edit)
	var reg_opt := OptionButton.new()
	reg_opt.focus_mode = Control.FOCUS_NONE
	for r_str: String in NetworkManager.REGIONS:
		if r_str != "All Regions":
			reg_opt.add_item(r_str)
	reg_opt.selected = 0
	room_row.add_child(reg_opt)
	vb.add_child(room_row)

	var ip_row := HBoxContainer.new()
	ip_row.add_theme_constant_override("separation", 8)
	_ip_input = LineEdit.new()
	_ip_input.text = "127.0.0.1"
	_ip_input.placeholder_text = "Host IP"
	_ip_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ip_row.add_child(_ip_input)
	_port_input = LineEdit.new()
	_port_input.text = str(NetworkManager.DEFAULT_PORT)
	_port_input.custom_minimum_size = Vector2(76, 0)
	ip_row.add_child(_port_input)
	var pin_edit := LineEdit.new()
	pin_edit.secret = true
	pin_edit.placeholder_text = "Room PIN (optional)"
	pin_edit.custom_minimum_size = Vector2(140, 0)
	ip_row.add_child(pin_edit)
	vb.add_child(ip_row)

	var lan_btns := HBoxContainer.new()
	lan_btns.add_theme_constant_override("separation", 10)
	var btn_host := _make_primary_button("Create / Host Room")
	btn_host.pressed.connect(func() -> void:
		if _network != null:
			var p: int = int(_port_input.text) if _port_input.text.is_valid_int() else NetworkManager.DEFAULT_PORT
			var reg: String = reg_opt.get_item_text(reg_opt.selected)
			if _network.host_room(rname_edit.text, GameSettings.get_active_display_name(), reg, pin_edit.text, p, GameSettings.mp_team_size):
				_switch_mode("lan")
	)
	var btn_join := _make_std_button("Join Room")
	btn_join.pressed.connect(func() -> void:
		if _network != null:
			var p: int = int(_port_input.text) if _port_input.text.is_valid_int() else NetworkManager.DEFAULT_PORT
			if _network.join_room(_ip_input.text, p, pin_edit.text):
				_switch_mode("lan")
	)
	var btn_disc := _make_std_button("Disconnect")
	btn_disc.pressed.connect(func() -> void:
		if _network != null:
			_network.disconnect_session()
			_switch_mode("vs_ai")
	)
	var btn_unban := _make_std_button("Clear Bans")
	btn_unban.pressed.connect(func() -> void:
		if _network != null:
			_network.clear_bans()
	)
	lan_btns.add_child(btn_host)
	lan_btns.add_child(btn_join)
	lan_btns.add_child(btn_disc)
	lan_btns.add_child(btn_unban)
	vb.add_child(lan_btns)

	_net_status_label = Label.new()
	_net_status_label.text = "Status: %s" % ("Active Room: " + NetworkManager.s_room_name if (_network != null and _network.is_active()) else "Offline")
	_net_status_label.modulate = Color(0.65, 0.90, 1.0)
	_net_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(_net_status_label)
	return vb


func _switch_mode(mode_name: String) -> void:
	GameSettings.set_game_mode(mode_name)
	GameSettings.save_all()
	mode_restart_requested.emit(mode_name)


func _on_network_status_changed(msg: String, _connected: bool) -> void:
	if _net_status_label != null:
		_net_status_label.text = "Status: " + msg


func _build_garage_page() -> Control:
	var vb := _make_page_vbox("Car Configuration & Performance Upgrades")
	var cfg: Dictionary = GameSettings.car_config

	var side_names: Array[String] = []
	for tc: Dictionary in GameSettings.TEAM_COLOR_PRESETS:
		side_names.append(str(tc["name"]))
	_add_option_row(vb, "Your Side Color (Home)", side_names, GameSettings.team_a_idx, func(idx: int) -> void:
		GameSettings.set_team_colors(idx, GameSettings.team_b_idx)
	)
	_add_option_row(vb, "Opponent Side Color (Away)", side_names, GameSettings.team_b_idx, func(idx: int) -> void:
		GameSettings.set_team_colors(GameSettings.team_a_idx, idx)
	)
	vb.add_child(HSeparator.new())
	# Color presets row
	var preset_lbl := Label.new()
	preset_lbl.text = "Paint Presets (applies live):"
	vb.add_child(preset_lbl)
	var preset_row := HBoxContainer.new()
	preset_row.add_theme_constant_override("separation", 8)
	var paints: Array[Array] = [
		["Cobalt Blue", Color(0.14, 0.48, 0.98), Color(0.08, 0.16, 0.30)],
		["Crimson", Color(0.95, 0.18, 0.22), Color(0.22, 0.06, 0.08)],
		["Neon Lime", Color(0.22, 0.92, 0.32), Color(0.06, 0.20, 0.10)],
		["Solar Gold", Color(0.98, 0.72, 0.12), Color(0.22, 0.14, 0.04)],
		["Phantom Purple", Color(0.62, 0.24, 0.98), Color(0.14, 0.06, 0.22)],
		["Stealth White", Color(0.94, 0.96, 1.0), Color(0.15, 0.20, 0.28)],
	]
	for p: Array in paints:
		var pb := _make_std_button(str(p[0]))
		var body_c: Color = p[1]
		var acc_c: Color = p[2]
		pb.pressed.connect(func() -> void:
			GameSettings.car_config["body_color"] = body_c
			GameSettings.car_config["accent_color"] = acc_c
			GameSettings.car_config_changed.emit()
			GameSettings.save_all()
		)
		preset_row.add_child(pb)
	vb.add_child(preset_row)

	_add_option_row(vb, "Spoiler Style", ["None", "Street", "GT Wing", "Aero Twin"], int(cfg["spoiler_style"]), func(idx: int) -> void:
		GameSettings.car_config["spoiler_style"] = idx
		GameSettings.car_config_changed.emit()
		GameSettings.save_all()
	)
	_add_toggle_row(vb, "Neon Underglow", bool(cfg["underglow_enabled"]), func(v: bool) -> void:
		GameSettings.car_config["underglow_enabled"] = v
		GameSettings.car_config_changed.emit()
		GameSettings.save_all()
	)
	var glow_opts: Array[String] = ["Electric Cyan", "Blue", "Orange", "Lime", "Magenta", "Gold"]
	var glow_cols: Array[Color] = [
		Color(0.20, 0.85, 1.0),
		Color(0.18, 0.45, 1.0),
		Color(1.0, 0.48, 0.12),
		Color(0.24, 1.0, 0.36),
		Color(1.0, 0.20, 0.82),
		Color(1.0, 0.86, 0.18),
	]
	_add_option_row(vb, "Underglow Color", glow_opts, 0, func(idx: int) -> void:
		GameSettings.car_config["underglow_color"] = glow_cols[idx]
		GameSettings.car_config_changed.emit()
		GameSettings.save_all()
	)
	_add_slider_row(vb, "Wheel Scale", 0.85, 1.25, 0.05, float(cfg["wheel_scale"]), "%.2fx", func(v: float) -> void:
		GameSettings.car_config["wheel_scale"] = v
		GameSettings.car_config_changed.emit()
		GameSettings.save_all()
	)

	vb.add_child(HSeparator.new())
	var tune_hdr := Label.new()
	tune_hdr.text = "Dynamic Chassis Tuning (Live Physics)"
	tune_hdr.add_theme_font_size_override("font_size", 17)
	vb.add_child(tune_hdr)

	_add_slider_row(vb, "Suspension Stiffness", 0.70, 1.40, 0.05, float(cfg["susp_stiffness"]), "%.2fx", func(v: float) -> void:
		GameSettings.car_config["susp_stiffness"] = v
		GameSettings.car_config_changed.emit()
		GameSettings.save_all()
	)
	_add_slider_row(vb, "Ride Height Offset", -0.12, 0.18, 0.02, float(cfg["ride_height"]), "%+.2f m", func(v: float) -> void:
		GameSettings.car_config["ride_height"] = v
		GameSettings.car_config_changed.emit()
		GameSettings.save_all()
	)
	_add_slider_row(vb, "Steering Response", 0.70, 1.50, 0.05, float(cfg["steer_tuning"]), "%.2fx", func(v: float) -> void:
		GameSettings.car_config["steer_tuning"] = v
		GameSettings.car_config_changed.emit()
		GameSettings.save_all()
	)
	_add_slider_row(vb, "Tire Grip / Drift", 0.60, 1.40, 0.05, float(cfg["grip_tuning"]), "%.2fx", func(v: float) -> void:
		GameSettings.car_config["grip_tuning"] = v
		GameSettings.car_config_changed.emit()
		GameSettings.save_all()
	)
	_add_slider_row(vb, "Jump Power", 0.85, 1.30, 0.05, float(cfg["jump_tuning"]), "%.2fx", func(v: float) -> void:
		GameSettings.car_config["jump_tuning"] = v
		GameSettings.car_config_changed.emit()
		GameSettings.save_all()
	)

	vb.add_child(HSeparator.new())
	var upg_hdr_row := HBoxContainer.new()
	var upg_hdr := Label.new()
	upg_hdr.text = "Performance Upgrades (Max Tier 5)"
	upg_hdr.add_theme_font_size_override("font_size", 17)
	upg_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	upg_hdr_row.add_child(upg_hdr)
	_points_label = Label.new()
	_points_label.modulate = Color(1.0, 0.86, 0.24)
	upg_hdr_row.add_child(_points_label)
	vb.add_child(upg_hdr_row)

	var upg_defs: Array[Array] = [
		["upg_engine", "Engine & Top Speed"],
		["upg_boost", "Turbo Boost & Efficiency"],
		["upg_handling", "Grip & Handling"],
		["upg_bumper", "Impact Bumper Power"],
		["upg_air", "Air Control & Dodge"],
	]
	for u: Array in upg_defs:
		var ukey: String = str(u[0])
		var uname: String = str(u[1])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var lbl := Label.new()
		lbl.text = uname
		lbl.custom_minimum_size = Vector2(230, 0)
		row.add_child(lbl)
		var lvl_lbl := Label.new()
		lvl_lbl.custom_minimum_size = Vector2(96, 0)
		row.add_child(lvl_lbl)
		var btn := _make_primary_button("Upgrade")
		btn.pressed.connect(func() -> void:
			if GameSettings.buy_upgrade(ukey):
				if _sound != null:
					_sound.play_boost_pad()
				_refresh_upgrades_ui()
		)
		row.add_child(btn)
		_upgrade_labels[ukey] = lvl_lbl
		_upgrade_btns[ukey] = btn
		vb.add_child(row)

	var reset_upg_btn := _make_std_button("Refund & Reset All Upgrades")
	reset_upg_btn.pressed.connect(func() -> void:
		GameSettings.reset_upgrades()
		_refresh_upgrades_ui()
	)
	vb.add_child(reset_upg_btn)
	_refresh_upgrades_ui()
	return vb


func _on_progress_changed(_points: int, _xp: int) -> void:
	_refresh_upgrades_ui()


func _refresh_upgrades_ui() -> void:
	if _points_label != null:
		_points_label.text = "Points: %d  |  XP: %d" % [GameSettings.upgrade_points, GameSettings.total_xp]
	for k: String in _upgrade_labels.keys():
		var lvl: int = int(GameSettings.car_config.get(k, 1))
		var lbl: Label = _upgrade_labels[k]
		var btn: Button = _upgrade_btns[k]
		lbl.text = "Tier %d / 5" % lvl
		if lvl >= 5:
			btn.text = "MAXED"
			btn.disabled = true
		else:
			var cost: int = GameSettings.get_upgrade_cost(lvl)
			btn.text = "Upgrade (%d pt)" % cost
			btn.disabled = GameSettings.upgrade_points < cost
