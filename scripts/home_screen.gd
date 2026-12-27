class_name HomeScreen
extends Node3D
## RaceBall Home Screen with a live orbiting 3D stadium & animated hero ball/car preview,
## arranged glass menu navigation, Online/Room/Local/AI modal, Save/Load slots,
## Achievements viewer, Settings, Garage, Game Info, Credits, T&C, and Exit Confirmation.

const ARENA_SCENE := "res://scenes/arena.tscn"

var _orbit_angle: float = 0.45
var _camera: Camera3D
var _demo_ball: MeshInstance3D
var _demo_car_blue: Node3D
var _demo_car_orange: Node3D

var _content_panel: PanelContainer
var _pages: Dictionary = {}
var _nav_buttons: Dictionary = {}
var _active_page: String = ""
var _status_toast: Label
var _toast_timer: float = 0.0
var _progress_summary: Label
var _corner_stats_label: Label
var _play_stats_label: Label
var _preview_env: Environment
var _preview_sun: DirectionalLight3D
var _auth_nav_btn: Button
var _admin_nav_btn: Button
var _admin_panel: AdminPanel
var _auth_status_lbl: Label
var _auth_signin_email_in: LineEdit
var _auth_signin_pass_in: LineEdit
var _auth_signup_name_in: LineEdit
var _auth_signup_email_in: LineEdit
var _auth_signup_pass_in: LineEdit
var _auth_reset_email_in: LineEdit
var _auth_tab_signin_btn: Button
var _auth_tab_signup_btn: Button
var _auth_tab_reset_btn: Button
var _auth_signin_view: VBoxContainer
var _auth_signup_view: VBoxContainer
var _auth_reset_view: VBoxContainer
var _auth_verify_box: PanelContainer
var _auth_verify_lbl: Label
var _auth_signed_in_box: VBoxContainer
var _auth_logged_out_box: VBoxContainer
var _auth_user_lbl: Label
var _cloud_profile_card: PanelContainer
var _cloud_profile_lbl: Label
var _profiles_locked_lbl: Label
var _profiles_friend_section: VBoxContainer
var _ban_box: VBoxContainer
var _ban_reason_lbl: Label
var _appeal_input: TextEdit
var _appeal_status_lbl: Label
var _my_appeals_list: VBoxContainer
var _exit_dialog: ConfirmationDialog
var _delete_dialog: ConfirmationDialog
var _pending_delete_slot: int = -1

var _slot_labels: Dictionary = {}
var _profiles_list_box: VBoxContainer
var _friends_list_box: VBoxContainer
var _new_profile_input: LineEdit
var _ach_container: VBoxContainer
var _garage_points_label: Label
var _garage_upgrade_labels: Dictionary = {}
var _garage_upgrade_btns: Dictionary = {}
var _leaderboard_box: VBoxContainer
var _tournament_box: VBoxContainer
var _cloud_rooms_box: VBoxContainer

var _room_name_input: LineEdit
var _host_name_input: LineEdit
var _region_host_opt: OptionButton
var _room_pin_input: LineEdit
var _region_filter_opt: OptionButton
var _rooms_list_box: VBoxContainer
var _ip_input: LineEdit
var _port_input: LineEdit
var _join_pin_input: LineEdit
var _net_status: Label
var _shield_status: Label
var _pin_dialog: ConfirmationDialog
var _pin_prompt_input: LineEdit
var _pending_join_room: Dictionary = {}
var _network: NetworkManager
var _sound: SoundManager
var _updater: UpdateChecker
var _update_banner_btn: Button
var _update_url: String = ""
var _update_status_lbl: Label

var _style_panel: StyleBoxFlat
var _style_btn: StyleBoxFlat
var _style_btn_primary: StyleBoxFlat
var _style_card: StyleBoxFlat


func _ready() -> void:
	get_tree().paused = false
	_sound = SoundManager.new()
	add_child(_sound)
	_network = NetworkManager.new()
	add_child(_network)
	_network.status_changed.connect(_on_network_status)
	_network.rooms_updated.connect(func(_r: Array[Dictionary]) -> void: _refresh_discovered_rooms())
	_network.security_alert.connect(func(msg: String) -> void:
		_show_toast("ANTI-BOT: " + msg)
		_refresh_shield_status()
	)
	_updater = UpdateChecker.new()
	add_child(_updater)
	_updater.update_available.connect(_on_update_available)
	_updater.up_to_date.connect(func(cur: String) -> void:
		if _update_status_lbl != null:
			_update_status_lbl.text = "You are on the latest version (%s)." % cur
	)
	_updater.check_failed.connect(func(reason: String) -> void:
		if _update_status_lbl != null:
			_update_status_lbl.text = reason
	)

	_init_styles()
	_build_live_3d_preview()
	_build_ui()
	_updater.check_now()

	FirebaseAuth.auth_state_changed.connect(_on_auth_state_changed)
	FirebaseAuth.auth_failed.connect(func(msg: String) -> void:
		if _auth_status_lbl != null:
			_auth_status_lbl.text = msg
			_auth_status_lbl.modulate = Color(1.0, 0.48, 0.48)
		_show_toast(msg)
	)
	FirebaseAuth.status_message.connect(func(msg: String) -> void:
		if _auth_status_lbl != null:
			_auth_status_lbl.text = msg
			_auth_status_lbl.modulate = Color(0.55, 0.96, 0.66)
		_show_toast(msg)
	)
	FirebaseAuth.admin_status_changed.connect(func(_is_adm: bool) -> void: _refresh_auth_ui())
	FirebaseAuth.ban_status_changed.connect(func(_is_b: bool, _r: String) -> void: _refresh_auth_ui())
	FirebaseAuth.email_verified_changed.connect(func(_v: bool) -> void: _refresh_auth_ui())
	FirebaseAuth.verification_sent.connect(func(ok: bool, msg: String) -> void:
		if _auth_verify_lbl != null:
			_auth_verify_lbl.text = msg
			_auth_verify_lbl.modulate = Color(0.50, 0.96, 0.66) if ok else Color(1.0, 0.48, 0.48)
		_show_toast(msg)
	)
	FirebaseAuth.appeal_submitted.connect(func(ok: bool, msg: String) -> void:
		if _appeal_status_lbl != null:
			_appeal_status_lbl.text = msg
			_appeal_status_lbl.modulate = Color(0.45, 1.0, 0.62) if ok else Color(1.0, 0.48, 0.48)
		_show_toast(msg)
	)
	FirebaseAuth.appeals_loaded.connect(_on_my_appeals_loaded)
	FirebaseAuth.leaderboard_loaded.connect(_on_leaderboard_loaded)
	FirebaseAuth.cloud_rooms_loaded.connect(_on_cloud_rooms_loaded)

	GameSettings.settings_changed.connect(_apply_preview_graphics)
	GameSettings.progress_changed.connect(func(_p: int, _x: int) -> void: _refresh_progress())
	GameSettings.profiles_changed.connect(func() -> void:
		_refresh_progress()
		_refresh_profiles_ui()
		_refresh_achievements()
	)
	_apply_preview_graphics()
	_refresh_auth_ui()
	_refresh_progress()

	# Require explicit Sign In or Guest selection so no personal name ever leaks before login
	if not FirebaseAuth.is_signed_in and not FirebaseAuth.is_guest_mode:
		_show_page("auth")
	else:
		_close_overlay()


func _unhandled_input(event: InputEvent) -> void:
	if _active_page != "" and event.is_action_pressed("pause_menu"):
		_close_overlay()
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_orbit_angle += delta * 0.14
	if _camera != null:
		var r: float = 34.0
		_camera.position = Vector3(sin(_orbit_angle) * r, 12.5 + sin(_orbit_angle * 1.7) * 2.2, cos(_orbit_angle) * 26.0)
		_camera.look_at(Vector3(0.0, 2.2, 0.0), Vector3.UP)

	var t: float = Time.get_ticks_msec() * 0.001
	if _demo_ball != null:
		_demo_ball.position = Vector3(sin(t * 0.85) * 14.0, 2.0 + absf(sin(t * 1.9)) * 4.5, cos(t * 0.65) * 18.0)
		_demo_ball.rotate_x(delta * 1.6)
		_demo_ball.rotate_z(delta * 1.1)

	if _demo_car_blue != null and _demo_ball != null:
		var b_pos: Vector3 = _demo_ball.position + Vector3(-5.0, 0.0, 6.0)
		_demo_car_blue.position = _demo_car_blue.position.lerp(Vector3(b_pos.x, 0.75, b_pos.z), delta * 2.4)
		var b_dir: Vector3 = (_demo_ball.position - _demo_car_blue.position)
		b_dir.y = 0.0
		if b_dir.length_squared() > 0.1:
			_demo_car_blue.look_at(_demo_car_blue.position + b_dir, Vector3.UP)

	if _demo_car_orange != null and _demo_ball != null:
		var o_pos: Vector3 = _demo_ball.position + Vector3(5.5, 0.0, -7.0)
		_demo_car_orange.position = _demo_car_orange.position.lerp(Vector3(o_pos.x, 0.75, o_pos.z), delta * 2.1)
		var o_dir: Vector3 = (_demo_ball.position - _demo_car_orange.position)
		o_dir.y = 0.0
		if o_dir.length_squared() > 0.1:
			_demo_car_orange.look_at(_demo_car_orange.position + o_dir, Vector3.UP)

	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0 and _status_toast != null:
			_status_toast.visible = false

	if _sound != null:
		_sound.update_car_audio(0.0, false, true)


func _build_live_3d_preview() -> void:
	# Twilight stadium sky + light
	var world_env := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var psm := ProceduralSkyMaterial.new()
	psm.sky_top_color = Color(0.05, 0.11, 0.24)
	psm.sky_horizon_color = Color(0.26, 0.36, 0.54)
	psm.ground_bottom_color = Color(0.04, 0.07, 0.12)
	sky.sky_material = psm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.8
	env.glow_enabled = bool(GameSettings.graphics.get("glow", true))
	env.glow_intensity = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_preview_env = env
	world_env.environment = env
	add_child(world_env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, 35.0, 0.0)
	sun.light_energy = 1.45
	sun.shadow_enabled = bool(GameSettings.graphics.get("shadows", true))
	_preview_sun = sun
	add_child(sun)

	# Reuse real PitchBuilder stadium
	var pitch := PitchBuilder.new()
	pitch.name = "PreviewPitch"
	add_child(pitch)

	# Pack the preview grandstands with live cheering fans!
	var preview_crowd := CrowdManager.new()
	preview_crowd.name = "PreviewCrowd"
	add_child(preview_crowd)

	# Animated hero ball
	_demo_ball = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.6
	sm.height = 3.2
	_demo_ball.mesh = sm
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.94, 0.97, 1.0)
	bmat.metallic = 0.35
	bmat.roughness = 0.2
	_demo_ball.material_override = bmat
	var belt := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.52
	tm.outer_radius = 1.66
	belt.mesh = tm
	var emat := StandardMaterial3D.new()
	emat.albedo_color = Color(0.2, 0.88, 1.0)
	emat.emission_enabled = true
	emat.emission = Color(0.2, 0.88, 1.0)
	emat.emission_energy_multiplier = 1.6
	belt.material_override = emat
	_demo_ball.add_child(belt)
	_demo_ball.position = Vector3(0.0, 2.0, 0.0)
	add_child(_demo_ball)

	_demo_car_blue = _make_demo_car(Color(0.14, 0.50, 1.0), Color(0.2, 0.85, 1.0))
	_demo_car_blue.position = Vector3(-8.0, 0.75, 14.0)
	add_child(_demo_car_blue)

	_demo_car_orange = _make_demo_car(Color(1.0, 0.46, 0.12), Color(1.0, 0.58, 0.16))
	_demo_car_orange.position = Vector3(8.0, 0.75, -14.0)
	add_child(_demo_car_orange)

	_camera = Camera3D.new()
	_camera.fov = 68.0
	_camera.far = 360.0
	_camera.current = true
	add_child(_camera)


func _make_demo_car(body_col: Color, glow_col: Color) -> Node3D:
	var n := Node3D.new()
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(2.0, 0.65, 3.8)
	body.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = body_col
	mat.metallic = 0.5
	mat.roughness = 0.22
	body.material_override = mat
	n.add_child(body)

	var cabin := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(1.5, 0.5, 1.7)
	cabin.mesh = cm
	cabin.position = Vector3(0.0, 0.52, 0.2)
	var cmat := StandardMaterial3D.new()
	cmat.albedo_color = Color(0.08, 0.14, 0.24)
	cmat.metallic = 0.65
	cmat.roughness = 0.12
	cabin.material_override = cmat
	n.add_child(cabin)

	var trail := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(0.55, 0.25, 2.2)
	trail.mesh = tm
	trail.position = Vector3(0.0, 0.05, 2.8)
	var tmat := StandardMaterial3D.new()
	tmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tmat.albedo_color = Color(glow_col.r, glow_col.g, glow_col.b, 0.72)
	tmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	trail.material_override = tmat
	n.add_child(trail)
	return n


func _init_styles() -> void:
	_style_panel = StyleBoxFlat.new()
	_style_panel.bg_color = Color(0.05, 0.09, 0.16, 0.78)
	_style_panel.border_color = Color(0.24, 0.58, 1.0, 0.62)
	_style_panel.set_border_width_all(2)
	_style_panel.set_corner_radius_all(14)

	_style_card = StyleBoxFlat.new()
	_style_card.bg_color = Color(0.08, 0.13, 0.22, 0.88)
	_style_card.border_color = Color(0.24, 0.45, 0.78, 0.45)
	_style_card.set_border_width_all(1)
	_style_card.set_corner_radius_all(10)

	_style_btn = StyleBoxFlat.new()
	_style_btn.bg_color = Color(0.11, 0.18, 0.29, 0.92)
	_style_btn.set_corner_radius_all(8)
	_style_btn.content_margin_left = 12
	_style_btn.content_margin_right = 12
	_style_btn.content_margin_top = 7
	_style_btn.content_margin_bottom = 7

	_style_btn_primary = StyleBoxFlat.new()
	_style_btn_primary.bg_color = Color(0.16, 0.52, 0.96, 1.0)
	_style_btn_primary.set_corner_radius_all(8)
	_style_btn_primary.content_margin_left = 12
	_style_btn_primary.content_margin_right = 12
	_style_btn_primary.content_margin_top = 7
	_style_btn_primary.content_margin_bottom = 7


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)

	# Ultra-light ambient tint only — keeps the live 3D stadium video crisp & bright
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.02, 0.04, 0.09, 0.12)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(shade)

	var outer_margin := MarginContainer.new()
	outer_margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	outer_margin.add_theme_constant_override("margin_left", 28)
	outer_margin.add_theme_constant_override("margin_right", 28)
	outer_margin.add_theme_constant_override("margin_top", 24)
	outer_margin.add_theme_constant_override("margin_bottom", 24)
	layer.add_child(outer_margin)

	var main_hbox := HBoxContainer.new()
	main_hbox.add_theme_constant_override("separation", 22)
	outer_margin.add_child(main_hbox)

	# Left Menu Rail (compact so the live 3D stadium shines across the whole viewport)
	var rail_panel := PanelContainer.new()
	rail_panel.custom_minimum_size = Vector2(276, 0)
	rail_panel.add_theme_stylebox_override("panel", _style_panel)
	main_hbox.add_child(rail_panel)

	var rail_m := MarginContainer.new()
	rail_m.add_theme_constant_override("margin_left", 18)
	rail_m.add_theme_constant_override("margin_right", 18)
	rail_m.add_theme_constant_override("margin_top", 18)
	rail_m.add_theme_constant_override("margin_bottom", 18)
	rail_panel.add_child(rail_m)

	var rail := VBoxContainer.new()
	rail.add_theme_constant_override("separation", 8)
	rail_m.add_child(rail)

	var brand_row := HBoxContainer.new()
	brand_row.add_theme_constant_override("separation", 10)
	var logo_tex := load("res://assets/raceball_logo.png") as Texture2D
	if logo_tex != null:
		var logo_rect := TextureRect.new()
		logo_rect.texture = logo_tex
		logo_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo_rect.custom_minimum_size = Vector2(52, 52)
		brand_row.add_child(logo_rect)
	var brand_col := VBoxContainer.new()
	var brand := Label.new()
	brand.text = "RACEBALL"
	brand.add_theme_font_size_override("font_size", 28)
	brand.modulate = Color(0.32, 0.78, 1.0)
	brand_col.add_child(brand)
	var tag := Label.new()
	tag.text = "CAR-FOOTBALL  " + GameSettings.APP_VERSION
	tag.add_theme_font_size_override("font_size", 10)
	tag.modulate = Color(1.0, 0.64, 0.22)
	brand_col.add_child(tag)
	brand_row.add_child(brand_col)
	rail.add_child(brand_row)

	_progress_summary = Label.new()
	_progress_summary.add_theme_font_size_override("font_size", 12)
	_progress_summary.modulate = Color(0.85, 0.92, 1.0)
	rail.add_child(_progress_summary)
	rail.add_child(HSeparator.new())

	var nav_scroll := ScrollContainer.new()
	nav_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	nav_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	rail.add_child(nav_scroll)

	var nav_vbox := VBoxContainer.new()
	nav_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav_vbox.add_theme_constant_override("separation", 5)
	nav_scroll.add_child(nav_vbox)

	var nav_items: Array[Array] = [
		["play", "Play"],
		["auth", "Account / Sign In"],
		["online", "Play Online / Rooms"],
		["tournament", "Tournament Cup"],
		["leaderboard", "Leaderboards"],
		["profiles", "Player Profiles"],
		["garage", "Car & Upgrades"],
		["saves", "Save / Load Progress"],
		["achievements", "Achievements"],
		["settings", "Settings"],
		["info", "Game Info"],
		["credits", "Credits"],
		["terms", "Terms & Conditions"],
		["admin", "Admin Panel"],
	]
	for item: Array in nav_items:
		var id: String = str(item[0])
		var text: String = str(item[1])
		var btn := _make_btn(text, id == "play")
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if id == "admin":
			btn.visible = false
			btn.modulate = Color(1.0, 0.84, 0.28)
			_admin_nav_btn = btn
		elif id == "auth":
			_auth_nav_btn = btn
		btn.pressed.connect(func() -> void:
			_sound.play_click()
			if _active_page == id:
				_close_overlay()
			else:
				_show_page(id)
		)
		nav_vbox.add_child(btn)
		_nav_buttons[id] = btn

	rail.add_child(HSeparator.new())
	var btn_exit := _make_btn("Exit Game", false)
	btn_exit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_exit.modulate = Color(1.0, 0.62, 0.62)
	btn_exit.pressed.connect(func() -> void:
		_sound.play_click()
		_exit_dialog.popup_centered()
	)
	rail.add_child(btn_exit)

	# Right open-space holder — content screen only appears when an option is clicked!
	var right_space := Control.new()
	right_space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_hbox.add_child(right_space)

	_content_panel = PanelContainer.new()
	_content_panel.visible = false
	_content_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_content_panel.offset_left = 12.0
	_content_panel.offset_right = -12.0
	_content_panel.offset_top = 8.0
	_content_panel.offset_bottom = -52.0
	_content_panel.add_theme_stylebox_override("panel", _style_panel)
	right_space.add_child(_content_panel)

	var cm := MarginContainer.new()
	cm.add_theme_constant_override("margin_left", 24)
	cm.add_theme_constant_override("margin_right", 24)
	cm.add_theme_constant_override("margin_top", 18)
	cm.add_theme_constant_override("margin_bottom", 18)
	_content_panel.add_child(cm)

	var panel_v := VBoxContainer.new()
	panel_v.add_theme_constant_override("separation", 10)
	cm.add_child(panel_v)

	var top_bar := HBoxContainer.new()
	var back_btn := _make_btn("<  Back to Arena View", false)
	back_btn.pressed.connect(func() -> void:
		_sound.play_click()
		_close_overlay()
	)
	top_bar.add_child(back_btn)
	var tb_sp := Control.new()
	tb_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_bar.add_child(tb_sp)
	var close_hint := Label.new()
	close_hint.text = "[Esc] Close"
	close_hint.modulate = Color(0.70, 0.80, 0.94)
	close_hint.add_theme_font_size_override("font_size", 12)
	top_bar.add_child(close_hint)
	panel_v.add_child(top_bar)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel_v.add_child(scroll)

	var holder := VBoxContainer.new()
	holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(holder)

	_pages["play"] = _build_play_page()
	_pages["auth"] = _build_auth_page()
	_pages["online"] = _build_online_page()
	_pages["tournament"] = _build_tournament_page()
	_pages["leaderboard"] = _build_leaderboard_page()
	_pages["profiles"] = _build_profiles_page()
	_pages["garage"] = _build_garage_page()
	_pages["saves"] = _build_saves_page()
	_pages["achievements"] = _build_achievements_page()
	_pages["settings"] = _build_settings_page()
	_pages["info"] = _build_info_page()
	_pages["credits"] = _build_credits_page()
	_pages["terms"] = _build_terms_page()
	_admin_panel = AdminPanel.new()
	_admin_panel.toast_requested.connect(_show_toast)
	_admin_panel.spectate_requested.connect(func(_uid: String, pname: String) -> void:
		_show_toast("Entering Invisible Spectator watching %s..." % pname)
		_launch_arena("vs_ai", GameSettings.ai_difficulty, false)
	)
	_pages["admin"] = _admin_panel

	for k: String in _pages.keys():
		var p: Control = _pages[k]
		p.visible = false
		holder.add_child(p)

	# Compact corner career strip floating cleanly over the bottom-right edge
	var corner_stats := PanelContainer.new()
	corner_stats.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	corner_stats.offset_left = -460.0
	corner_stats.offset_right = -28.0
	corner_stats.offset_top = -62.0
	corner_stats.offset_bottom = -22.0
	corner_stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	corner_stats.add_theme_stylebox_override("panel", _style_card)
	var cs_m := MarginContainer.new()
	cs_m.add_theme_constant_override("margin_left", 14)
	cs_m.add_theme_constant_override("margin_right", 14)
	cs_m.add_theme_constant_override("margin_top", 6)
	cs_m.add_theme_constant_override("margin_bottom", 6)
	corner_stats.add_child(cs_m)
	_corner_stats_label = Label.new()
	_corner_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_corner_stats_label.add_theme_font_size_override("font_size", 12)
	cs_m.add_child(_corner_stats_label)
	layer.add_child(corner_stats)

	# Floating update alert pill — auto-sizes leftwards (never clips) and shifts panel below so it never overlaps [Esc] Close
	_update_banner_btn = _make_btn("Update Available!", true)
	_update_banner_btn.visible = false
	_update_banner_btn.clip_text = false
	_update_banner_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_update_banner_btn.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_update_banner_btn.offset_left = -28.0
	_update_banner_btn.offset_right = -28.0
	_update_banner_btn.offset_top = 16.0
	_update_banner_btn.offset_bottom = 50.0
	_update_banner_btn.custom_minimum_size = Vector2(0, 34)
	_update_banner_btn.pressed.connect(func() -> void:
		if not _update_url.is_empty():
			OS.shell_open(_update_url)
	)
	layer.add_child(_update_banner_btn)

	# Toast message bar at top center (never overlaps left rail or bottom-right stats)
	_status_toast = Label.new()
	_status_toast.visible = false
	_status_toast.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_status_toast.offset_top = 18.0
	_status_toast.offset_bottom = 48.0
	_status_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_toast.add_theme_font_size_override("font_size", 16)
	_status_toast.modulate = Color(1.0, 0.88, 0.28)
	layer.add_child(_status_toast)

	# Exit Confirmation Dialog
	_exit_dialog = ConfirmationDialog.new()
	_exit_dialog.title = "Exit RaceBall"
	_exit_dialog.dialog_text = "Are you sure you want to exit RaceBall?\nYour latest progress is auto-saved."
	_exit_dialog.ok_button_text = "Exit Game"
	_exit_dialog.cancel_button_text = "Cancel"
	_exit_dialog.confirmed.connect(func() -> void:
		GameSettings.save_all()
		get_tree().quit()
	)
	layer.add_child(_exit_dialog)

	# Delete Slot Confirmation Dialog
	_delete_dialog = ConfirmationDialog.new()
	_delete_dialog.title = "Delete Save Slot"
	_delete_dialog.dialog_text = "Delete this saved slot permanently?"
	_delete_dialog.ok_button_text = "Delete"
	_delete_dialog.confirmed.connect(func() -> void:
		if _pending_delete_slot > 0:
			GameSettings.delete_slot(_pending_delete_slot)
			_refresh_slots()
			_show_toast("Deleted Save Slot %d." % _pending_delete_slot)
			_pending_delete_slot = -1
	)
	layer.add_child(_delete_dialog)

	# Private Room PIN Prompt Dialog
	_pin_dialog = ConfirmationDialog.new()
	_pin_dialog.title = "Private Room — Enter Key (PIN)"
	_pin_dialog.ok_button_text = "Join Room"
	var pin_v := VBoxContainer.new()
	var pin_lbl := Label.new()
	pin_lbl.text = "This room requires the host's private invitation key (PIN):"
	pin_v.add_child(pin_lbl)
	_pin_prompt_input = LineEdit.new()
	_pin_prompt_input.secret = true
	_pin_prompt_input.placeholder_text = "Enter private room key / PIN"
	pin_v.add_child(_pin_prompt_input)
	_pin_dialog.add_child(pin_v)
	_pin_dialog.confirmed.connect(func() -> void:
		if not _pending_join_room.is_empty():
			var ip_addr: String = str(_pending_join_room.get("ip", "127.0.0.1"))
			var r_port: int = int(_pending_join_room.get("port", NetworkManager.DEFAULT_PORT))
			var entered_pin: String = _pin_prompt_input.text.strip_edges()
			if entered_pin.is_empty():
				_show_toast("Private room requires a valid key/PIN!")
				return
			_network.join_room(ip_addr, r_port, entered_pin)
			_pin_prompt_input.text = ""
			_pending_join_room = {}
	)
	layer.add_child(_pin_dialog)


func _close_overlay() -> void:
	_active_page = ""
	if _network != null:
		_network.stop_discovery()
	if _content_panel != null:
		_content_panel.visible = false
	for k: String in _pages.keys():
		var p: Control = _pages[k]
		p.visible = false
	for k: String in _nav_buttons.keys():
		var b: Button = _nav_buttons[k]
		b.add_theme_stylebox_override("normal", _style_btn_primary if k == "play" else _style_btn)


func _show_page(id: String) -> void:
	_active_page = id
	if _content_panel != null:
		_content_panel.visible = true
	for k: String in _pages.keys():
		var p: Control = _pages[k]
		p.visible = (k == id)
	for k: String in _nav_buttons.keys():
		var b: Button = _nav_buttons[k]
		b.add_theme_stylebox_override("normal", _style_btn_primary if k == id else _style_btn)
	if id == "saves":
		_refresh_slots()
	elif id == "achievements":
		_refresh_achievements()
	elif id == "garage":
		_refresh_garage_upgrades()
	elif id == "profiles":
		_refresh_profiles_ui()
	elif id == "auth":
		_refresh_auth_ui()
		if FirebaseAuth.is_signed_in:
			FirebaseAuth.load_my_appeals()
	elif id == "admin":
		if _admin_panel != null:
			_admin_panel.refresh_all()
	elif id == "leaderboard":
		if _leaderboard_box != null:
			FirebaseAuth.fetch_leaderboard()
	elif id == "tournament":
		_refresh_tournament_ui()
	elif id == "online":
		if _host_name_input != null and FirebaseAuth.is_signed_in:
			_host_name_input.text = GameSettings.get_active_display_name()
		if _network != null:
			_network.start_discovery()
		_refresh_discovered_rooms()
		_refresh_shield_status()
		FirebaseAuth.fetch_cloud_rooms("All Regions")
	elif _network != null:
		_network.stop_discovery()


func _apply_preview_graphics() -> void:
	if _preview_env != null:
		_preview_env.glow_enabled = bool(GameSettings.graphics.get("glow", true))
	if _preview_sun != null:
		_preview_sun.shadow_enabled = bool(GameSettings.graphics.get("shadows", true))


func _on_auth_state_changed(signed_in: bool) -> void:
	_refresh_auth_ui()
	_refresh_progress()
	if signed_in:
		_show_toast("Signed in as %s!" % FirebaseAuth.get_auth_label())
		if _host_name_input != null:
			_host_name_input.text = GameSettings.get_active_display_name()
		if not FirebaseAuth.is_banned:
			_close_overlay()


func _refresh_auth_ui() -> void:
	if _admin_nav_btn != null:
		_admin_nav_btn.visible = FirebaseAuth.is_signed_in and FirebaseAuth.is_admin
	if _auth_nav_btn != null:
		if FirebaseAuth.is_signed_in:
			_auth_nav_btn.text = "Account (%s)" % GameSettings.get_active_display_name().left(12)
		elif FirebaseAuth.is_guest_mode:
			_auth_nav_btn.text = "Account (Guest)"
		else:
			_auth_nav_btn.text = "Account / Sign In"
	if _auth_signed_in_box != null:
		_auth_signed_in_box.visible = FirebaseAuth.is_signed_in
	if _auth_logged_out_box != null:
		_auth_logged_out_box.visible = not FirebaseAuth.is_signed_in
	if _auth_user_lbl != null and FirebaseAuth.is_signed_in:
		var role_txt: String = "  [DEVELOPER ADMIN]" if FirebaseAuth.is_admin else ""
		var st_txt: String = "BANNED" if FirebaseAuth.is_banned else "ACTIVE"
		var ver_txt: String = "Verified" if FirebaseAuth.email_verified else "Unverified (check inbox)"
		_auth_user_lbl.text = "Signed in: %s%s\nEmail: %s  (%s)\nStatus: %s   |   Level %d (%d XP)" % [
			FirebaseAuth.display_name,
			role_txt,
			FirebaseAuth.email,
			ver_txt,
			st_txt,
			GameSettings.get_level_from_xp(GameSettings.total_xp),
			GameSettings.total_xp,
		]
	if _auth_verify_box != null:
		_auth_verify_box.visible = FirebaseAuth.is_signed_in and not FirebaseAuth.email_verified
	if _ban_box != null:
		_ban_box.visible = FirebaseAuth.is_signed_in and FirebaseAuth.is_banned
	if _ban_reason_lbl != null and FirebaseAuth.is_banned:
		var br: String = FirebaseAuth.ban_reason if not FirebaseAuth.ban_reason.is_empty() else "Fair-play violation / cheating detected."
		_ban_reason_lbl.text = "Your account is currently BANNED from Single Player & Multiplayer.\nReason: %s\n\nYou can submit a request below asking Admin (Sidharth Prem) to review and revoke your ban." % br
	_refresh_profiles_ui()


func _make_btn(txt: String, primary: bool) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", _style_btn_primary if primary else _style_btn)
	return b


func _make_page_header(title_text: String) -> VBoxContainer:
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 12)
	var h := Label.new()
	h.text = title_text
	h.add_theme_font_size_override("font_size", 26)
	vb.add_child(h)
	vb.add_child(HSeparator.new())
	return vb


func _show_toast(msg: String) -> void:
	if _status_toast == null:
		return
	_status_toast.text = msg
	_status_toast.visible = true
	_toast_timer = 2.6


func _launch_arena(mode: String, difficulty: int = -1, tutorial: bool = false) -> void:
	if FirebaseAuth.is_signed_in and FirebaseAuth.is_banned:
		_show_toast("Account is banned! Open Account to submit an unban appeal.")
		_show_page("auth")
		return
	if not FirebaseAuth.can_play_single_player():
		_show_toast("Please sign in (or choose Guest mode) first.")
		_show_page("auth")
		return
	if mode == "lan" and not FirebaseAuth.can_play_multiplayer():
		_show_toast("Sign in with an authorized account to play online multiplayer!")
		_show_page("auth")
		return
	GameSettings.set_game_mode(mode, difficulty, tutorial)
	GameSettings.save_all()
	_sound.play_click()
	get_tree().change_scene_to_file(ARENA_SCENE)


func _refresh_progress() -> void:
	var ach_done: int = GameSettings.get_unlocked_achievement_count()
	var shown_name: String = FirebaseAuth.get_auth_label()
	if _progress_summary != null:
		if not FirebaseAuth.is_signed_in and not FirebaseAuth.is_guest_mode:
			_progress_summary.text = "Not Signed In — Login to load profile"
		else:
			_progress_summary.text = "%s  |  Lv.%d  |  XP: %d  |  Pts: %d  |  Ach: %d/%d" % [
				shown_name,
				GameSettings.get_level_from_xp(GameSettings.total_xp),
				GameSettings.total_xp,
				GameSettings.upgrade_points,
				ach_done,
				GameSettings.ACHIEVEMENTS.size()
			]
	var hl_text: String = "Goals: %d   |   Wins: %d   |   Best Shot: %d KM/H   |   Boost Pads: %d" % [
		int(GameSettings.stats.get("goals_total", 0)),
		int(GameSettings.stats.get("wins_total", 0)),
		int(roundf(float(GameSettings.stats.get("max_shot_kmh", 0.0)))),
		int(GameSettings.stats.get("boost_pads_collected", 0)),
	]
	if _corner_stats_label != null:
		_corner_stats_label.text = hl_text
	if _play_stats_label != null:
		_play_stats_label.text = "Career Highlights:  " + hl_text
	_refresh_garage_upgrades()


func _switch_auth_tab(tab_id: String) -> void:
	if _auth_signin_view != null:
		_auth_signin_view.visible = (tab_id == "signin")
	if _auth_signup_view != null:
		_auth_signup_view.visible = (tab_id == "signup")
	if _auth_reset_view != null:
		_auth_reset_view.visible = (tab_id == "reset")
	if _auth_tab_signin_btn != null:
		_auth_tab_signin_btn.add_theme_stylebox_override("normal", _style_btn_primary if tab_id == "signin" else _style_btn)
	if _auth_tab_signup_btn != null:
		_auth_tab_signup_btn.add_theme_stylebox_override("normal", _style_btn_primary if tab_id == "signup" else _style_btn)
	if _auth_tab_reset_btn != null:
		_auth_tab_reset_btn.add_theme_stylebox_override("normal", _style_btn_primary if tab_id == "reset" else _style_btn)


func _build_auth_page() -> Control:
	var vb := _make_page_header("Account & Authentication")

	if not FirebaseAuth.is_configured:
		var warn := Label.new()
		warn.text = "Setup Notice: " + FirebaseAuth.get_setup_hint()
		warn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		warn.modulate = Color(1.0, 0.78, 0.28)
		vb.add_child(warn)

	_auth_status_lbl = Label.new()
	_auth_status_lbl.text = "Sign in so only your name, profile, XP, and achievements appear on your devices."
	_auth_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_auth_status_lbl.modulate = Color(0.75, 0.90, 1.0)
	vb.add_child(_auth_status_lbl)

	# Logged-out container with separate Sign In / Create Account / Reset Password entities
	_auth_logged_out_box = VBoxContainer.new()
	_auth_logged_out_box.add_theme_constant_override("separation", 12)

	var tab_row := HFlowContainer.new()
	tab_row.add_theme_constant_override("h_separation", 8)
	tab_row.add_theme_constant_override("v_separation", 6)
	_auth_tab_signin_btn = _make_btn("Sign In", true)
	_auth_tab_signin_btn.custom_minimum_size = Vector2(120, 38)
	_auth_tab_signup_btn = _make_btn("Create Account", false)
	_auth_tab_signup_btn.custom_minimum_size = Vector2(150, 38)
	_auth_tab_reset_btn = _make_btn("Reset Password", false)
	_auth_tab_reset_btn.custom_minimum_size = Vector2(146, 38)
	_auth_tab_signin_btn.pressed.connect(func() -> void: _switch_auth_tab("signin"))
	_auth_tab_signup_btn.pressed.connect(func() -> void: _switch_auth_tab("signup"))
	_auth_tab_reset_btn.pressed.connect(func() -> void: _switch_auth_tab("reset"))
	tab_row.add_child(_auth_tab_signin_btn)
	tab_row.add_child(_auth_tab_signup_btn)
	tab_row.add_child(_auth_tab_reset_btn)
	_auth_logged_out_box.add_child(tab_row)

	# --- 1. SIGN IN ENTITY ---
	var si_card := PanelContainer.new()
	si_card.add_theme_stylebox_override("panel", _style_card)
	var sim := MarginContainer.new()
	sim.add_theme_constant_override("margin_left", 16)
	sim.add_theme_constant_override("margin_right", 16)
	sim.add_theme_constant_override("margin_top", 14)
	sim.add_theme_constant_override("margin_bottom", 14)
	si_card.add_child(sim)
	_auth_signin_view = VBoxContainer.new()
	_auth_signin_view.add_theme_constant_override("separation", 10)
	var si_hdr := Label.new()
	si_hdr.text = "Sign In to Your Account"
	si_hdr.add_theme_font_size_override("font_size", 17)
	_auth_signin_view.add_child(si_hdr)
	var si_id_lbl := Label.new()
	si_id_lbl.text = "Email Address or Display Name:"
	si_id_lbl.add_theme_font_size_override("font_size", 12)
	si_id_lbl.modulate = Color(0.78, 0.88, 1.0)
	_auth_signin_view.add_child(si_id_lbl)
	_auth_signin_email_in = LineEdit.new()
	_auth_signin_email_in.placeholder_text = "Enter your email address (or saved display name)"
	_auth_signin_view.add_child(_auth_signin_email_in)
	var si_pw_lbl := Label.new()
	si_pw_lbl.text = "Password:"
	si_pw_lbl.add_theme_font_size_override("font_size", 12)
	si_pw_lbl.modulate = Color(0.78, 0.88, 1.0)
	_auth_signin_view.add_child(si_pw_lbl)
	_auth_signin_pass_in = LineEdit.new()
	_auth_signin_pass_in.secret = true
	_auth_signin_pass_in.placeholder_text = "Enter your password"
	_auth_signin_view.add_child(_auth_signin_pass_in)
	var si_actions := HFlowContainer.new()
	si_actions.add_theme_constant_override("h_separation", 12)
	si_actions.add_theme_constant_override("v_separation", 8)
	var btn_login := _make_btn("Sign In", true)
	btn_login.custom_minimum_size = Vector2(140, 42)
	btn_login.pressed.connect(func() -> void:
		_auth_status_lbl.text = "Signing in..."
		_auth_status_lbl.modulate = Color(0.75, 0.90, 1.0)
		FirebaseAuth.sign_in(_auth_signin_email_in.text, _auth_signin_pass_in.text)
	)
	var btn_forgot_link := LinkButton.new()
	btn_forgot_link.text = "Forgot / Reset Password?"
	btn_forgot_link.underline = LinkButton.UNDERLINE_MODE_ALWAYS
	btn_forgot_link.modulate = Color(0.42, 0.84, 1.0)
	btn_forgot_link.pressed.connect(func() -> void:
		if _auth_signin_email_in.text.contains("@"):
			_auth_reset_email_in.text = _auth_signin_email_in.text
		_switch_auth_tab("reset")
	)
	si_actions.add_child(btn_login)
	si_actions.add_child(btn_forgot_link)
	_auth_signin_view.add_child(si_actions)
	sim.add_child(_auth_signin_view)

	# --- 2. CREATE ACCOUNT (SIGN UP) ENTITY ---
	_auth_signup_view = VBoxContainer.new()
	_auth_signup_view.visible = false
	_auth_signup_view.add_theme_constant_override("separation", 10)
	var su_hdr := Label.new()
	su_hdr.text = "Create a New Account"
	su_hdr.add_theme_font_size_override("font_size", 17)
	_auth_signup_view.add_child(su_hdr)
	var su_note := Label.new()
	su_note.text = "After clicking Create Account, a verification link will be sent to your email address."
	su_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	su_note.add_theme_font_size_override("font_size", 12)
	su_note.modulate = Color(0.76, 0.86, 0.98)
	_auth_signup_view.add_child(su_note)
	_auth_signup_name_in = LineEdit.new()
	_auth_signup_name_in.placeholder_text = "Display Name (shown to other players)"
	_auth_signup_view.add_child(_auth_signup_name_in)
	_auth_signup_email_in = LineEdit.new()
	_auth_signup_email_in.placeholder_text = "Email Address (for verification & login)"
	_auth_signup_view.add_child(_auth_signup_email_in)
	_auth_signup_pass_in = LineEdit.new()
	_auth_signup_pass_in.secret = true
	_auth_signup_pass_in.placeholder_text = "Password (min 6 characters)"
	_auth_signup_view.add_child(_auth_signup_pass_in)
	var btn_reg := _make_btn("Create Account & Send Verification", true)
	btn_reg.custom_minimum_size = Vector2(240, 42)
	btn_reg.pressed.connect(func() -> void:
		_auth_status_lbl.text = "Creating account & sending verification email..."
		_auth_status_lbl.modulate = Color(0.75, 0.90, 1.0)
		FirebaseAuth.sign_up(_auth_signup_email_in.text, _auth_signup_pass_in.text, _auth_signup_name_in.text)
	)
	_auth_signup_view.add_child(btn_reg)
	sim.add_child(_auth_signup_view)

	# --- 3. RESET PASSWORD ENTITY ---
	_auth_reset_view = VBoxContainer.new()
	_auth_reset_view.visible = false
	_auth_reset_view.add_theme_constant_override("separation", 10)
	var rs_hdr := Label.new()
	rs_hdr.text = "Reset Your Password"
	rs_hdr.add_theme_font_size_override("font_size", 17)
	_auth_reset_view.add_child(rs_hdr)
	var rs_note := Label.new()
	rs_note.text = "Enter your registered email address. We'll send a secure verification link so you can confirm it's you and create a new password."
	rs_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rs_note.add_theme_font_size_override("font_size", 12)
	rs_note.modulate = Color(0.76, 0.86, 0.98)
	_auth_reset_view.add_child(rs_note)
	_auth_reset_email_in = LineEdit.new()
	_auth_reset_email_in.placeholder_text = "Registered email address"
	_auth_reset_view.add_child(_auth_reset_email_in)
	var rs_btns := HFlowContainer.new()
	rs_btns.add_theme_constant_override("h_separation", 10)
	rs_btns.add_theme_constant_override("v_separation", 8)
	var btn_send_reset := _make_btn("Send Password Reset Link", true)
	btn_send_reset.custom_minimum_size = Vector2(210, 42)
	btn_send_reset.pressed.connect(func() -> void:
		_auth_status_lbl.text = "Sending verification & password reset link..."
		_auth_status_lbl.modulate = Color(0.75, 0.90, 1.0)
		FirebaseAuth.send_password_reset(_auth_reset_email_in.text)
	)
	var btn_back_si := _make_btn("< Back to Sign In", false)
	btn_back_si.pressed.connect(func() -> void: _switch_auth_tab("signin"))
	rs_btns.add_child(btn_send_reset)
	rs_btns.add_child(btn_back_si)
	_auth_reset_view.add_child(rs_btns)
	sim.add_child(_auth_reset_view)

	_auth_logged_out_box.add_child(si_card)

	var btn_guest := _make_btn("Continue as Guest (Offline Solo Only)", false)
	btn_guest.pressed.connect(func() -> void:
		FirebaseAuth.enter_guest_mode()
		_refresh_auth_ui()
		_refresh_progress()
		_close_overlay()
	)
	_auth_logged_out_box.add_child(btn_guest)
	vb.add_child(_auth_logged_out_box)

	# Logged-in Account Box
	_auth_signed_in_box = VBoxContainer.new()
	_auth_signed_in_box.visible = false
	_auth_signed_in_box.add_theme_constant_override("separation", 10)
	_auth_user_lbl = Label.new()
	_auth_user_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_auth_user_lbl.add_theme_font_size_override("font_size", 15)
	_auth_signed_in_box.add_child(_auth_user_lbl)

	# Email verification prompt (visible when account email isn't verified yet)
	_auth_verify_box = PanelContainer.new()
	_auth_verify_box.visible = false
	_auth_verify_box.add_theme_stylebox_override("panel", _style_card)
	var vm := MarginContainer.new()
	vm.add_theme_constant_override("margin_left", 14)
	vm.add_theme_constant_override("margin_right", 14)
	vm.add_theme_constant_override("margin_top", 10)
	vm.add_theme_constant_override("margin_bottom", 10)
	_auth_verify_box.add_child(vm)
	var vv := VBoxContainer.new()
	vv.add_theme_constant_override("separation", 8)
	vm.add_child(vv)
	_auth_verify_lbl = Label.new()
	_auth_verify_lbl.text = "Please verify your email address using the link sent to your inbox."
	_auth_verify_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_auth_verify_lbl.modulate = Color(1.0, 0.84, 0.34)
	vv.add_child(_auth_verify_lbl)
	var v_btns := HFlowContainer.new()
	v_btns.add_theme_constant_override("h_separation", 8)
	v_btns.add_theme_constant_override("v_separation", 6)
	var btn_resend := _make_btn("Resend Verification Email", true)
	btn_resend.pressed.connect(func() -> void: FirebaseAuth.send_email_verification())
	var btn_chk_ver := _make_btn("I've Verified — Check Status", false)
	btn_chk_ver.pressed.connect(func() -> void: FirebaseAuth.check_email_verified())
	v_btns.add_child(btn_resend)
	v_btns.add_child(btn_chk_ver)
	vv.add_child(v_btns)
	_auth_signed_in_box.add_child(_auth_verify_box)

	var si_btns := HFlowContainer.new()
	si_btns.add_theme_constant_override("h_separation", 10)
	si_btns.add_theme_constant_override("v_separation", 8)
	var btn_sync := _make_btn("Sync Cloud Progress", true)
	btn_sync.pressed.connect(func() -> void:
		FirebaseAuth.refresh_my_ban_status()
		FirebaseAuth.check_email_verified()
		_show_toast("Syncing cloud progress...")
	)
	var btn_logout := _make_btn("Sign Out", false)
	btn_logout.modulate = Color(1.0, 0.60, 0.60)
	btn_logout.pressed.connect(func() -> void:
		FirebaseAuth.sign_out()
		_refresh_auth_ui()
		_refresh_progress()
	)
	si_btns.add_child(btn_sync)
	si_btns.add_child(btn_logout)
	_auth_signed_in_box.add_child(si_btns)

	# Banned Account Banner + Unban Appeal Request Form
	_ban_box = VBoxContainer.new()
	_ban_box.visible = false
	_ban_box.add_theme_constant_override("separation", 8)
	var ban_card := PanelContainer.new()
	ban_card.add_theme_stylebox_override("panel", _style_card)
	var bm := MarginContainer.new()
	bm.add_theme_constant_override("margin_left", 14)
	bm.add_theme_constant_override("margin_right", 14)
	bm.add_theme_constant_override("margin_top", 12)
	bm.add_theme_constant_override("margin_bottom", 12)
	ban_card.add_child(bm)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 8)
	bm.add_child(bv)
	var bt := Label.new()
	bt.text = "ACCOUNT BANNED — Request Admin Review"
	bt.add_theme_font_size_override("font_size", 18)
	bt.modulate = Color(1.0, 0.36, 0.36)
	bv.add_child(bt)
	_ban_reason_lbl = Label.new()
	_ban_reason_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bv.add_child(_ban_reason_lbl)
	_appeal_input = TextEdit.new()
	_appeal_input.custom_minimum_size = Vector2(0, 84)
	_appeal_input.placeholder_text = "Explain politely why your ban should be revoked..."
	bv.add_child(_appeal_input)
	var btn_appeal := _make_btn("Request Admin to Revoke Ban", true)
	btn_appeal.pressed.connect(func() -> void:
		FirebaseAuth.submit_ban_appeal(_appeal_input.text)
		_appeal_input.text = ""
	)
	bv.add_child(btn_appeal)
	_appeal_status_lbl = Label.new()
	_appeal_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bv.add_child(_appeal_status_lbl)
	_ban_box.add_child(ban_card)
	_auth_signed_in_box.add_child(_ban_box)

	_my_appeals_list = VBoxContainer.new()
	_my_appeals_list.add_theme_constant_override("separation", 6)
	_auth_signed_in_box.add_child(_my_appeals_list)
	vb.add_child(_auth_signed_in_box)
	_switch_auth_tab("signin")
	return vb


func _on_my_appeals_loaded(appeals: Array[Dictionary]) -> void:
	if _my_appeals_list == null:
		return
	for c: Node in _my_appeals_list.get_children():
		_my_appeals_list.remove_child(c)
		c.queue_free()
	if appeals.is_empty():
		return
	var h := Label.new()
	h.text = "Your Ban Appeal History:"
	h.modulate = Color(0.76, 0.88, 1.0)
	_my_appeals_list.add_child(h)
	for a: Dictionary in appeals:
		var st: String = str(a.get("status", "pending")).to_upper()
		var note: String = str(a.get("adminNote", ""))
		var lbl := Label.new()
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.text = "[%s] \"%s\"%s" % [st, str(a.get("message", "")), ("\n  Admin note: " + note) if not note.is_empty() else ""]
		lbl.modulate = Color(1.0, 0.82, 0.25) if st == "PENDING" else (Color(0.42, 1.0, 0.58) if st == "APPROVED" else Color(1.0, 0.48, 0.48))
		_my_appeals_list.add_child(lbl)


func _build_play_page() -> Control:
	var vb := _make_page_header("Welcome to RaceBall")

	var desc := Label.new()
	desc.text = "Live 3D stadium running in the background! Jump right into a solo match, learn mechanics in the interactive tutorial, or open Play Online / Rooms to play with friends."
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.modulate = Color(0.84, 0.90, 0.98)
	vb.add_child(desc)

	var side_names: Array[String] = []
	for tc: Dictionary in GameSettings.TEAM_COLOR_PRESETS:
		side_names.append(str(tc["name"]))
	var color_row := HBoxContainer.new()
	color_row.add_theme_constant_override("separation", 10)
	var a_lbl := Label.new()
	a_lbl.text = "Your Side:"
	color_row.add_child(a_lbl)
	var opt_a := OptionButton.new()
	opt_a.focus_mode = Control.FOCUS_NONE
	for sn: String in side_names:
		opt_a.add_item(sn)
	opt_a.selected = GameSettings.team_a_idx
	opt_a.item_selected.connect(func(idx: int) -> void:
		GameSettings.set_team_colors(idx, GameSettings.team_b_idx)
		_show_toast("Your side color: %s" % GameSettings.team_a_name)
	)
	color_row.add_child(opt_a)
	var b_lbl := Label.new()
	b_lbl.text = "Opponent:"
	color_row.add_child(b_lbl)
	var opt_b := OptionButton.new()
	opt_b.focus_mode = Control.FOCUS_NONE
	for sn: String in side_names:
		opt_b.add_item(sn)
	opt_b.selected = GameSettings.team_b_idx
	opt_b.item_selected.connect(func(idx: int) -> void:
		GameSettings.set_team_colors(GameSettings.team_a_idx, idx)
		_show_toast("Opponent side color: %s" % GameSettings.team_b_name)
	)
	color_row.add_child(opt_b)
	vb.add_child(color_row)

	var btn_solo := _make_btn("Single Player (Play %dv%d vs AI)" % [GameSettings.mp_team_size, GameSettings.mp_team_size], true)
	btn_solo.custom_minimum_size = Vector2(0, 54)
	btn_solo.add_theme_font_size_override("font_size", 18)
	btn_solo.pressed.connect(func() -> void: _launch_arena("vs_ai", GameSettings.ai_difficulty, false))
	vb.add_child(btn_solo)

	var ts_row := HBoxContainer.new()
	ts_row.add_theme_constant_override("separation", 8)
	var ts_lbl := Label.new()
	ts_lbl.text = "Team Size:"
	ts_row.add_child(ts_lbl)
	for sz: int in GameSettings.TEAM_SIZE_OPTIONS:
		var tb := _make_btn("%dv%d" % [sz, sz], sz == GameSettings.mp_team_size)
		var size_val: int = sz
		tb.pressed.connect(func() -> void:
			GameSettings.mp_team_size = size_val
			GameSettings.save_all()
			btn_solo.text = "Single Player (Play %dv%d vs AI)" % [size_val, size_val]
			_show_toast("Team size set to %dv%d (Field: %s)" % [size_val, size_val, str(GameSettings.get_field_dimensions()["label"])])
		)
		ts_row.add_child(tb)
	vb.add_child(ts_row)

	var btn_tut := _make_btn("Practice Match & Interactive Tutorials", false)
	btn_tut.custom_minimum_size = Vector2(0, 48)
	btn_tut.pressed.connect(func() -> void: _launch_arena("free_play", 0, true))
	vb.add_child(btn_tut)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var btn_local := _make_btn("Local 2P (Shared Keyboard)", false)
	btn_local.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_local.custom_minimum_size = Vector2(0, 44)
	btn_local.pressed.connect(func() -> void: _launch_arena("local_2p", 0, false))
	var btn_online := _make_btn("Play Online / Create or Join Room", false)
	btn_online.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_online.custom_minimum_size = Vector2(0, 44)
	btn_online.pressed.connect(func() -> void: _show_page("online"))
	row.add_child(btn_local)
	row.add_child(btn_online)
	vb.add_child(row)

	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 12)
	var btn_garage := _make_btn("Customize Car & Upgrades", false)
	btn_garage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_garage.pressed.connect(func() -> void: _show_page("garage"))
	var btn_saves := _make_btn("Retrieve / Save Progress", false)
	btn_saves.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_saves.pressed.connect(func() -> void: _show_page("saves"))
	row2.add_child(btn_garage)
	row2.add_child(btn_saves)
	vb.add_child(row2)

	var theme_row := HBoxContainer.new()
	theme_row.add_theme_constant_override("separation", 10)
	var th_lbl := Label.new()
	th_lbl.text = "Stadium Theme:"
	theme_row.add_child(th_lbl)
	var th_opt := OptionButton.new()
	th_opt.focus_mode = Control.FOCUS_NONE
	th_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for tname: String in GameSettings.STADIUM_THEMES:
		th_opt.add_item(tname)
	th_opt.selected = GameSettings.stadium_theme
	th_opt.item_selected.connect(func(idx: int) -> void:
		GameSettings.stadium_theme = idx
		GameSettings.save_all()
		_show_toast("Stadium set to %s!" % GameSettings.STADIUM_THEMES[idx])
	)
	theme_row.add_child(th_opt)
	var btn_watch := _make_btn("Spectate AI", false)
	btn_watch.pressed.connect(func() -> void:
		GameSettings.spectate_mode = true
		GameSettings.spectate_invisible = false
		GameSettings.spectate_target_name = "AI Match"
		_launch_arena("vs_ai", 2, false)
	)
	theme_row.add_child(btn_watch)
	vb.add_child(theme_row)

	vb.add_child(HSeparator.new())
	var stats_card := PanelContainer.new()
	stats_card.add_theme_stylebox_override("panel", _style_card)
	var sm := MarginContainer.new()
	sm.add_theme_constant_override("margin_left", 14)
	sm.add_theme_constant_override("margin_right", 14)
	sm.add_theme_constant_override("margin_top", 10)
	sm.add_theme_constant_override("margin_bottom", 10)
	stats_card.add_child(sm)
	_play_stats_label = Label.new()
	_play_stats_label.text = "Career Highlights:  Goals: %d   |   Wins: %d   |   Best Shot: %d KM/H   |   Boost Pads: %d" % [
		int(GameSettings.stats.get("goals_total", 0)),
		int(GameSettings.stats.get("wins_total", 0)),
		int(roundf(float(GameSettings.stats.get("max_shot_kmh", 0.0)))),
		int(GameSettings.stats.get("boost_pads_collected", 0)),
	]
	sm.add_child(_play_stats_label)
	vb.add_child(stats_card)
	return vb


func _build_online_page() -> Control:
	var vb := _make_page_header("Play Online & Multiplayer Rooms")

	var install_note := Label.new()
	install_note.text = "Note: Each player needs RaceBall installed on their PC/device (same Wi-Fi/LAN for automatic region discovery; bots are strictly banned in multiplayer rooms)."
	install_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	install_note.modulate = Color(0.84, 0.90, 0.98)
	install_note.add_theme_font_size_override("font_size", 12)
	vb.add_child(install_note)

	# --- Anti-Bot Shield Status Bar ---
	var shield_card := PanelContainer.new()
	shield_card.add_theme_stylebox_override("panel", _style_card)
	var shm := MarginContainer.new()
	shm.add_theme_constant_override("margin_left", 12)
	shm.add_theme_constant_override("margin_right", 12)
	shm.add_theme_constant_override("margin_top", 8)
	shm.add_theme_constant_override("margin_bottom", 8)
	shield_card.add_child(shm)
	var sh_row := HBoxContainer.new()
	shm.add_child(sh_row)
	_shield_status = Label.new()
	_shield_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shield_status.add_theme_font_size_override("font_size", 12)
	_shield_status.modulate = Color(0.40, 1.0, 0.58)
	sh_row.add_child(_shield_status)
	var btn_clear_bans := _make_btn("Clear Bans", false)
	btn_clear_bans.pressed.connect(func() -> void:
		_network.clear_bans()
		_refresh_shield_status()
	)
	sh_row.add_child(btn_clear_bans)
	vb.add_child(shield_card)

	# --- Create Room (Host) ---
	var room_box := PanelContainer.new()
	room_box.add_theme_stylebox_override("panel", _style_card)
	var rm := MarginContainer.new()
	rm.add_theme_constant_override("margin_left", 14)
	rm.add_theme_constant_override("margin_right", 14)
	rm.add_theme_constant_override("margin_top", 12)
	rm.add_theme_constant_override("margin_bottom", 12)
	room_box.add_child(rm)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 8)
	rm.add_child(rv)
	var rl := Label.new()
	rl.text = "Create Room (Host)"
	rl.add_theme_font_size_override("font_size", 17)
	rv.add_child(rl)

	var rname_row := HBoxContainer.new()
	rname_row.add_theme_constant_override("separation", 8)
	var rn_lbl := Label.new()
	rn_lbl.text = "Room Name:"
	rn_lbl.custom_minimum_size = Vector2(105, 0)
	rname_row.add_child(rn_lbl)
	_room_name_input = LineEdit.new()
	_room_name_input.text = "RaceBall Room 1"
	_room_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rname_row.add_child(_room_name_input)
	var hn_lbl := Label.new()
	hn_lbl.text = "Host:"
	rname_row.add_child(hn_lbl)
	_host_name_input = LineEdit.new()
	_host_name_input.text = GameSettings.get_active_display_name()
	_host_name_input.custom_minimum_size = Vector2(120, 0)
	rname_row.add_child(_host_name_input)
	rv.add_child(rname_row)

	var cfg_row := HBoxContainer.new()
	cfg_row.add_theme_constant_override("separation", 8)
	var reg_lbl := Label.new()
	reg_lbl.text = "Region:"
	reg_lbl.custom_minimum_size = Vector2(105, 0)
	cfg_row.add_child(reg_lbl)
	_region_host_opt = OptionButton.new()
	_region_host_opt.focus_mode = Control.FOCUS_NONE
	for r_str: String in NetworkManager.REGIONS:
		if r_str != "All Regions":
			_region_host_opt.add_item(r_str)
	_region_host_opt.selected = 0
	cfg_row.add_child(_region_host_opt)

	var key_lbl := Label.new()
	key_lbl.text = "Private PIN:"
	cfg_row.add_child(key_lbl)
	_room_pin_input = LineEdit.new()
	_room_pin_input.secret = true
	_room_pin_input.placeholder_text = "Optional (blank = Public)"
	_room_pin_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cfg_row.add_child(_room_pin_input)
	rv.add_child(cfg_row)

	var priv_note := Label.new()
	priv_note.text = "PvP Privacy: Only your Name, Level & XP are visible to other players — Achievements, Stats & Tuning stay strictly PRIVATE!"
	priv_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	priv_note.modulate = Color(0.45, 0.90, 1.0)
	priv_note.add_theme_font_size_override("font_size", 12)
	rv.add_child(priv_note)

	var pvp_cfg_row := HBoxContainer.new()
	pvp_cfg_row.add_theme_constant_override("separation", 8)
	var ts_opt := OptionButton.new()
	ts_opt.focus_mode = Control.FOCUS_NONE
	for sz: int in GameSettings.TEAM_SIZE_OPTIONS:
		ts_opt.add_item("%dv%d" % [sz, sz])
	ts_opt.selected = maxi(GameSettings.TEAM_SIZE_OPTIONS.find(GameSettings.mp_team_size), 0)
	ts_opt.item_selected.connect(func(idx: int) -> void:
		GameSettings.mp_team_size = GameSettings.TEAM_SIZE_OPTIONS[idx]
		GameSettings.save_all()
	)
	pvp_cfg_row.add_child(ts_opt)

	var fld_opt := OptionButton.new()
	fld_opt.focus_mode = Control.FOCUS_NONE
	for fl: String in GameSettings.FIELD_MODE_LABELS:
		fld_opt.add_item(fl)
	fld_opt.selected = GameSettings.mp_field_mode
	fld_opt.item_selected.connect(func(idx: int) -> void:
		GameSettings.mp_field_mode = idx
		GameSettings.save_all()
	)
	pvp_cfg_row.add_child(fld_opt)

	var crd_opt := OptionButton.new()
	crd_opt.focus_mode = Control.FOCUS_NONE
	for cl: String in GameSettings.CROWD_DENSITY_LABELS:
		crd_opt.add_item("Crowd: " + cl)
	crd_opt.selected = GameSettings.mp_crowd_density
	crd_opt.item_selected.connect(func(idx: int) -> void:
		GameSettings.mp_crowd_density = idx
		GameSettings.save_all()
	)
	pvp_cfg_row.add_child(crd_opt)

	var role_opt := OptionButton.new()
	role_opt.focus_mode = Control.FOCUS_NONE
	for rl_s: String in GameSettings.PLAYER_ROLE_LABELS:
		role_opt.add_item(rl_s)
	role_opt.selected = GameSettings.mp_player_role
	role_opt.item_selected.connect(func(idx: int) -> void:
		GameSettings.mp_player_role = idx
		GameSettings.save_all()
	)
	pvp_cfg_row.add_child(role_opt)
	rv.add_child(pvp_cfg_row)

	var host_btns := HBoxContainer.new()
	host_btns.add_theme_constant_override("separation", 8)
	var btn_create := _make_btn("Create Room", true)
	btn_create.pressed.connect(func() -> void:
		var p: int = int(_port_input.text) if _port_input.text.is_valid_int() else NetworkManager.DEFAULT_PORT
		var selected_reg: String = _region_host_opt.get_item_text(_region_host_opt.selected)
		if _network.host_room(_room_name_input.text, _host_name_input.text, selected_reg, _room_pin_input.text, p, GameSettings.mp_team_size):
			var rid: String = "rm_%s" % FirebaseAuth.uid.left(12) if FirebaseAuth.is_signed_in else "rm_local"
			FirebaseAuth.publish_cloud_room(rid, {
				"name": _room_name_input.text,
				"region": selected_reg,
				"ip": _network.get_local_ip(),
				"port": p,
				"private": _network.is_private_room,
				"team_size": GameSettings.mp_team_size,
				"players": 1,
				"max_players": GameSettings.mp_team_size * 2,
			})
			_show_toast("PvP %dv%d Room hosted & listed! PIN protected: %s" % [GameSettings.mp_team_size, GameSettings.mp_team_size, "YES" if _network.is_private_room else "NO"])
	)
	var btn_close := _make_btn("Close Room", false)
	btn_close.pressed.connect(func() -> void:
		_network.disconnect_session()
		_refresh_discovered_rooms()
	)
	var btn_enter := _make_btn("Enter Match Arena", true)
	btn_enter.pressed.connect(func() -> void: _launch_arena("lan", -1, false))
	host_btns.add_child(btn_create)
	host_btns.add_child(btn_close)
	host_btns.add_child(btn_enter)
	rv.add_child(host_btns)

	_net_status = Label.new()
	_net_status.text = "Status: Offline (Your LAN IP: %s)" % _network.get_local_ip()
	_net_status.modulate = Color(0.62, 0.90, 1.0)
	_net_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rv.add_child(_net_status)
	vb.add_child(room_box)

	# --- Region-Wise Room Discovery ---
	var disc_box := PanelContainer.new()
	disc_box.add_theme_stylebox_override("panel", _style_card)
	var dm := MarginContainer.new()
	dm.add_theme_constant_override("margin_left", 14)
	dm.add_theme_constant_override("margin_right", 14)
	dm.add_theme_constant_override("margin_top", 12)
	dm.add_theme_constant_override("margin_bottom", 12)
	disc_box.add_child(dm)
	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 8)
	dm.add_child(dv)

	var d_hdr := HBoxContainer.new()
	d_hdr.add_theme_constant_override("separation", 8)
	var d_lbl := Label.new()
	d_lbl.text = "Discover Rooms"
	d_lbl.add_theme_font_size_override("font_size", 17)
	d_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	d_hdr.add_child(d_lbl)
	_region_filter_opt = OptionButton.new()
	_region_filter_opt.focus_mode = Control.FOCUS_NONE
	for r_str: String in NetworkManager.REGIONS:
		_region_filter_opt.add_item(r_str)
	_region_filter_opt.selected = 0
	_region_filter_opt.item_selected.connect(func(_idx: int) -> void: _refresh_discovered_rooms())
	d_hdr.add_child(_region_filter_opt)
	var btn_ref := _make_btn("Refresh", false)
	btn_ref.pressed.connect(func() -> void: _refresh_discovered_rooms())
	d_hdr.add_child(btn_ref)
	dv.add_child(d_hdr)

	_rooms_list_box = VBoxContainer.new()
	_rooms_list_box.add_theme_constant_override("separation", 6)
	dv.add_child(_rooms_list_box)

	var cr_lbl := Label.new()
	cr_lbl.text = "Global Cloud Room Directory (Cross-Internet Listing):"
	cr_lbl.add_theme_font_size_override("font_size", 13)
	cr_lbl.modulate = Color(0.45, 0.90, 1.0)
	dv.add_child(cr_lbl)
	_cloud_rooms_box = VBoxContainer.new()
	_cloud_rooms_box.add_theme_constant_override("separation", 4)
	dv.add_child(_cloud_rooms_box)

	# Manual direct IP + Port + Optional PIN fallback
	var ip_row := HBoxContainer.new()
	ip_row.add_theme_constant_override("separation", 8)
	_ip_input = LineEdit.new()
	_ip_input.text = "127.0.0.1"
	_ip_input.placeholder_text = "Host IP"
	_ip_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ip_row.add_child(_ip_input)
	_port_input = LineEdit.new()
	_port_input.text = str(NetworkManager.DEFAULT_PORT)
	_port_input.custom_minimum_size = Vector2(72, 0)
	ip_row.add_child(_port_input)
	_join_pin_input = LineEdit.new()
	_join_pin_input.secret = true
	_join_pin_input.placeholder_text = "PIN (if private)"
	_join_pin_input.custom_minimum_size = Vector2(120, 0)
	ip_row.add_child(_join_pin_input)
	var btn_direct_join := _make_btn("Direct Join", false)
	btn_direct_join.pressed.connect(func() -> void:
		var p: int = int(_port_input.text) if _port_input.text.is_valid_int() else NetworkManager.DEFAULT_PORT
		_network.join_room(_ip_input.text, p, _join_pin_input.text)
	)
	ip_row.add_child(btn_direct_join)
	dv.add_child(ip_row)
	vb.add_child(disc_box)

	# --- Offline Modes (clearly separated from online anti-bot rooms) ---
	var off_row := HBoxContainer.new()
	off_row.add_theme_constant_override("separation", 8)
	for pair: Array in [["Offline: Easy AI", 0], ["Offline: Normal AI", 1], ["Offline: Pro AI", 2]]:
		var b := _make_btn(str(pair[0]), false)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var diff: int = int(pair[1])
		b.pressed.connect(func() -> void: _launch_arena("vs_ai", diff, false))
		off_row.add_child(b)
	vb.add_child(off_row)

	var btn_local := _make_btn("Play Local 2P (Shared Keyboard: P1 WASD, P2 Arrows)", false)
	btn_local.pressed.connect(func() -> void: _launch_arena("local_2p", 0, false))
	vb.add_child(btn_local)

	_refresh_shield_status()
	_refresh_discovered_rooms()
	return vb


func _refresh_shield_status() -> void:
	if _shield_status == null or _network == null:
		return
	_shield_status.text = "Anti-Bot Shield: ACTIVE  |  No Bots in MP  |  SHA-256 PIN Auth  |  3-Strike Ban  |  Banned IPs: %d" % _network.get_banned_count()


func _refresh_discovered_rooms() -> void:
	if _rooms_list_box == null or _network == null:
		return
	for c: Node in _rooms_list_box.get_children():
		_rooms_list_box.remove_child(c)
		c.queue_free()

	var reg_filter: String = "All Regions"
	if _region_filter_opt != null and _region_filter_opt.selected >= 0:
		reg_filter = _region_filter_opt.get_item_text(_region_filter_opt.selected)

	var rooms: Array[Dictionary] = _network.get_discovered_rooms(reg_filter)
	if rooms.is_empty():
		var empty := Label.new()
		empty.text = "No rooms found in '%s' yet. Hosts on your Wi-Fi/LAN appear here automatically." % reg_filter
		empty.modulate = Color(0.72, 0.80, 0.90)
		empty.add_theme_font_size_override("font_size", 12)
		_rooms_list_box.add_child(empty)
		return

	for room: Dictionary in rooms:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var is_priv: bool = bool(room.get("private", false))
		var badge := Label.new()
		badge.text = "[PRIVATE]" if is_priv else "[PUBLIC]"
		badge.custom_minimum_size = Vector2(78, 0)
		badge.modulate = Color(1.0, 0.72, 0.24) if is_priv else Color(0.38, 1.0, 0.56)
		row.add_child(badge)

		var info := Label.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var ts_d: int = int(room.get("team_size", 1))
		info.text = "%s  (%dv%d)  —  Host: %s  |  %s  |  %d/%d" % [
			str(room.get("name", "Room")),
			ts_d,
			ts_d,
			str(room.get("host", "Host")),
			str(room.get("region", "Asia")),
			int(room.get("players", 1)),
			int(room.get("max_players", ts_d * 2)),
		]
		row.add_child(info)

		var btn_j := _make_btn("Join" if not is_priv else "Join (PIN)", true)
		var room_copy: Dictionary = room.duplicate()
		btn_j.pressed.connect(func() -> void:
			if bool(room_copy.get("private", false)):
				_pending_join_room = room_copy
				_pin_prompt_input.text = ""
				_pin_dialog.popup_centered()
			else:
				_network.join_room(str(room_copy.get("ip", "127.0.0.1")), int(room_copy.get("port", NetworkManager.DEFAULT_PORT)), "")
		)
		row.add_child(btn_j)
		_rooms_list_box.add_child(row)


func _on_network_status(msg: String, _connected: bool) -> void:
	if _net_status != null:
		_net_status.text = "Status: " + msg


func _build_saves_page() -> Control:
	var vb := _make_page_header("Save & Retrieve Progress")
	var note := Label.new()
	note.text = "Your settings, upgrades, XP, stats, and achievements are auto-saved continuously. Use the 3 manual slots below to snapshot or restore your progress anytime."
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.modulate = Color(0.80, 0.88, 0.98)
	vb.add_child(note)

	for slot in range(1, GameSettings.SLOT_COUNT + 1):
		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _style_card)
		var m := MarginContainer.new()
		m.add_theme_constant_override("margin_left", 14)
		m.add_theme_constant_override("margin_right", 14)
		m.add_theme_constant_override("margin_top", 10)
		m.add_theme_constant_override("margin_bottom", 10)
		card.add_child(m)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		m.add_child(row)

		var info_v := VBoxContainer.new()
		info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var s_title := Label.new()
		s_title.text = "Save Slot %d" % slot
		s_title.add_theme_font_size_override("font_size", 17)
		info_v.add_child(s_title)
		var s_desc := Label.new()
		s_desc.add_theme_font_size_override("font_size", 12)
		s_desc.modulate = Color(0.75, 0.84, 0.96)
		info_v.add_child(s_desc)
		_slot_labels[slot] = s_desc
		row.add_child(info_v)

		var btn_save := _make_btn("Save", true)
		btn_save.pressed.connect(func() -> void:
			GameSettings.save_to_slot(slot)
			_refresh_slots()
			_show_toast("Progress saved to Slot %d!" % slot)
		)
		var btn_load := _make_btn("Load", false)
		btn_load.pressed.connect(func() -> void:
			if GameSettings.load_from_slot(slot):
				_refresh_progress()
				_show_toast("Loaded progress from Slot %d!" % slot)
			else:
				_show_toast("Slot %d is empty." % slot)
		)
		var btn_del := _make_btn("Delete", false)
		btn_del.modulate = Color(1.0, 0.65, 0.65)
		btn_del.pressed.connect(func() -> void:
			_pending_delete_slot = slot
			_delete_dialog.popup_centered()
		)
		row.add_child(btn_save)
		row.add_child(btn_load)
		row.add_child(btn_del)
		vb.add_child(card)

	_refresh_slots()
	return vb


func _refresh_slots() -> void:
	for slot: int in _slot_labels.keys():
		var lbl: Label = _slot_labels[slot]
		lbl.text = GameSettings.get_slot_summary(slot)


func _build_profiles_page() -> Control:
	var vb := _make_page_header("Player Profiles")

	# --- Section 1: Authenticated Cloud Profile & Friends (ONLY visible after Sign In!) ---
	_profiles_locked_lbl = Label.new()
	_profiles_locked_lbl.text = "Sign in on the Account tab to view your personal profile, Friend Code, and connect with other players."
	_profiles_locked_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_profiles_locked_lbl.modulate = Color(1.0, 0.82, 0.34)
	vb.add_child(_profiles_locked_lbl)

	_cloud_profile_card = PanelContainer.new()
	_cloud_profile_card.add_theme_stylebox_override("panel", _style_card)
	var cpm := MarginContainer.new()
	cpm.add_theme_constant_override("margin_left", 16)
	cpm.add_theme_constant_override("margin_right", 16)
	cpm.add_theme_constant_override("margin_top", 12)
	cpm.add_theme_constant_override("margin_bottom", 12)
	_cloud_profile_card.add_child(cpm)
	_cloud_profile_lbl = Label.new()
	_cloud_profile_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cloud_profile_lbl.add_theme_font_size_override("font_size", 15)
	cpm.add_child(_cloud_profile_lbl)
	vb.add_child(_cloud_profile_card)

	_profiles_friend_section = VBoxContainer.new()
	_profiles_friend_section.add_theme_constant_override("separation", 8)
	var f_hdr := Label.new()
	f_hdr.text = "Connect With Players"
	f_hdr.add_theme_font_size_override("font_size", 17)
	f_hdr.modulate = Color(0.45, 0.90, 1.0)
	_profiles_friend_section.add_child(f_hdr)
	var f_note := Label.new()
	f_note.text = "Privacy: Connected players see only your Display Name, Level & XP. Achievements & private stats stay hidden."
	f_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	f_note.add_theme_font_size_override("font_size", 12)
	f_note.modulate = Color(0.76, 0.84, 0.94)
	_profiles_friend_section.add_child(f_note)
	var f_add_row := HBoxContainer.new()
	f_add_row.add_theme_constant_override("separation", 8)
	var f_code_in := LineEdit.new()
	f_code_in.placeholder_text = "Friend Code (e.g. RB-A1B2-C3)"
	f_code_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	f_add_row.add_child(f_code_in)
	var f_name_in := LineEdit.new()
	f_name_in.placeholder_text = "Friend Name"
	f_name_in.custom_minimum_size = Vector2(140, 0)
	f_add_row.add_child(f_name_in)
	var btn_conn := _make_btn("Connect", true)
	btn_conn.pressed.connect(func() -> void:
		if GameSettings.add_connected_friend(f_code_in.text, f_name_in.text, 1, 0):
			_show_toast("Connected with %s!" % f_name_in.text)
			f_code_in.text = ""
			f_name_in.text = ""
	)
	f_add_row.add_child(btn_conn)
	_profiles_friend_section.add_child(f_add_row)
	_friends_list_box = VBoxContainer.new()
	_friends_list_box.add_theme_constant_override("separation", 6)
	_profiles_friend_section.add_child(_friends_list_box)
	vb.add_child(_profiles_friend_section)

	# --- Section 2: Offline Shared-Keyboard (Local 2P) Slots ---
	vb.add_child(HSeparator.new())
	var lp_hdr_row := HBoxContainer.new()
	lp_hdr_row.add_theme_constant_override("separation", 10)
	var lp_hdr := Label.new()
	lp_hdr.text = "Offline Local Slots (Shared Keyboard 2P Only)"
	lp_hdr.add_theme_font_size_override("font_size", 16)
	lp_hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lp_hdr_row.add_child(lp_hdr)
	var btn_clear_lp := _make_btn("Clear Local Profiles", false)
	btn_clear_lp.modulate = Color(1.0, 0.62, 0.62)
	btn_clear_lp.pressed.connect(func() -> void:
		GameSettings.clear_local_profiles()
		_show_toast("Cleared old local profiles on this device.")
	)
	lp_hdr_row.add_child(btn_clear_lp)
	vb.add_child(lp_hdr_row)

	var lp_note := Label.new()
	lp_note.text = "Saved locally on this device (kept across updates). Click 'Clear Local Profiles' above to remove any old pre-login profile names."
	lp_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lp_note.add_theme_font_size_override("font_size", 12)
	lp_note.modulate = Color(0.75, 0.84, 0.94)
	vb.add_child(lp_note)

	var add_row := HBoxContainer.new()
	add_row.add_theme_constant_override("separation", 8)
	_new_profile_input = LineEdit.new()
	_new_profile_input.placeholder_text = "Add offline local slot name..."
	_new_profile_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_row.add_child(_new_profile_input)
	var btn_add := _make_btn("Add Slot", false)
	btn_add.pressed.connect(func() -> void:
		var nm: String = _new_profile_input.text.strip_edges()
		if nm.is_empty():
			_show_toast("Please enter a name.")
			return
		var new_id: String = GameSettings.create_profile(nm)
		_new_profile_input.text = ""
		GameSettings.select_p2_profile(new_id)
		_show_toast("Added local slot: %s" % nm)
	)
	add_row.add_child(btn_add)
	vb.add_child(add_row)

	_profiles_list_box = VBoxContainer.new()
	_profiles_list_box.add_theme_constant_override("separation", 8)
	vb.add_child(_profiles_list_box)

	_refresh_profiles_ui()
	return vb


func _refresh_profiles_ui() -> void:
	var signed_in: bool = FirebaseAuth.is_signed_in
	if _profiles_locked_lbl != null:
		_profiles_locked_lbl.visible = not signed_in
	if _cloud_profile_card != null:
		_cloud_profile_card.visible = signed_in
	if _profiles_friend_section != null:
		_profiles_friend_section.visible = signed_in
	if _cloud_profile_lbl != null and signed_in:
		var my_card: Dictionary = GameSettings.get_public_profile_card()
		_cloud_profile_lbl.text = "%s   |   Friend Code: %s\nLevel %d   |   XP: %d   |   Upgrade Pts: %d   |   Achievements: %d/%d" % [
			str(my_card["name"]),
			str(my_card["code"]),
			int(my_card["level"]),
			int(my_card["xp"]),
			GameSettings.upgrade_points,
			GameSettings.get_unlocked_achievement_count(),
			GameSettings.ACHIEVEMENTS.size(),
		]

	if _profiles_list_box == null:
		return
	for c: Node in _profiles_list_box.get_children():
		_profiles_list_box.remove_child(c)
		c.queue_free()

	# Hide local profile cards while completely signed out so old saved names never leak!
	if not signed_in and not FirebaseAuth.is_guest_mode:
		var hint := Label.new()
		hint.text = "Offline local slots are hidden until you sign in or choose Guest mode."
		hint.modulate = Color(0.68, 0.76, 0.88)
		hint.add_theme_font_size_override("font_size", 12)
		_profiles_list_box.add_child(hint)
	else:
		var single_p: bool = (GameSettings.profiles.size() <= 1)
		for p: Dictionary in GameSettings.get_profile_list():
			var pid: String = str(p["id"])
			var pname: String = str(p.get("name", pid))
			var is_p1: bool = (pid == GameSettings.active_profile_p1)
			var is_p2: bool = (pid == GameSettings.active_profile_p2) and not single_p
			var p_stats: Dictionary = p.get("stats", {})
			var ach_count: int = GameSettings.get_profile_achievement_count(pid)

			var card := PanelContainer.new()
			card.add_theme_stylebox_override("panel", _style_card)
			var m := MarginContainer.new()
			m.add_theme_constant_override("margin_left", 14)
			m.add_theme_constant_override("margin_right", 14)
			m.add_theme_constant_override("margin_top", 10)
			m.add_theme_constant_override("margin_bottom", 10)
			card.add_child(m)

			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			m.add_child(row)

			var info := VBoxContainer.new()
			info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var tags: String = ""
			if is_p1:
				tags += " [LOCAL P1]"
			if is_p2:
				tags += " [LOCAL P2]"
			var t := Label.new()
			t.text = "%s%s" % [pname, tags]
			t.add_theme_font_size_override("font_size", 15)
			t.modulate = Color(0.38, 0.86, 1.0) if is_p1 else (Color(1.0, 0.68, 0.28) if is_p2 else Color(0.95, 0.97, 1.0))
			info.add_child(t)
			var sub := Label.new()
			sub.text = "XP: %d  |  Pts: %d  |  Goals: %d  |  Wins: %d  |  Ach: %d/%d" % [
				int(p.get("xp", 0)),
				int(p.get("upgrade_points", 0)),
				int(p_stats.get("goals_total", 0)),
				int(p_stats.get("wins_total", 0)),
				ach_count,
				GameSettings.ACHIEVEMENTS.size(),
			]
			sub.add_theme_font_size_override("font_size", 12)
			sub.modulate = Color(0.76, 0.84, 0.94)
			info.add_child(sub)
			row.add_child(info)

			if not single_p:
				var btn_p1 := _make_btn("P1", is_p1)
				btn_p1.pressed.connect(func() -> void:
					GameSettings.select_p1_profile(pid)
					_show_toast("%s set as Local P1" % pname)
				)
				var btn_p2 := _make_btn("P2", is_p2)
				btn_p2.pressed.connect(func() -> void:
					GameSettings.select_p2_profile(pid)
					_show_toast("%s set as Local P2" % pname)
				)
				row.add_child(btn_p1)
				row.add_child(btn_p2)
				var btn_del := _make_btn("Del", false)
				btn_del.modulate = Color(1.0, 0.62, 0.62)
				btn_del.pressed.connect(func() -> void:
					GameSettings.delete_profile(pid)
					_show_toast("Deleted local slot: %s" % pname)
				)
				row.add_child(btn_del)

			_profiles_list_box.add_child(card)

	if _friends_list_box != null:
		for fc: Node in _friends_list_box.get_children():
			_friends_list_box.remove_child(fc)
			fc.queue_free()
		if GameSettings.connected_friends.is_empty():
			var empty_fr := Label.new()
			empty_fr.text = "No connected players yet. Share your Friend Code above to connect!"
			empty_fr.modulate = Color(0.68, 0.76, 0.88)
			empty_fr.add_theme_font_size_override("font_size", 12)
			_friends_list_box.add_child(empty_fr)
		else:
			for fr: Dictionary in GameSettings.connected_friends:
				var fr_row := HBoxContainer.new()
				fr_row.add_theme_constant_override("separation", 10)
				var fr_lbl := Label.new()
				fr_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				fr_lbl.text = "%s  (%s)  —  Lv.%d  |  %d XP  [Private Data Hidden]" % [
					str(fr.get("name", "Player")),
					str(fr.get("code", "")),
					int(fr.get("level", 1)),
					int(fr.get("xp", 0)),
				]
				fr_row.add_child(fr_lbl)
				var fr_code: String = str(fr.get("code", ""))
				var btn_rm := _make_btn("Remove", false)
				btn_rm.pressed.connect(func() -> void:
					GameSettings.remove_connected_friend(fr_code)
					_show_toast("Disconnected friend.")
				)
				fr_row.add_child(btn_rm)
				_friends_list_box.add_child(fr_row)


func _build_achievements_page() -> Control:
	var vb := _make_page_header("Achievements & Rewards")
	_ach_container = VBoxContainer.new()
	_ach_container.add_theme_constant_override("separation", 8)
	vb.add_child(_ach_container)
	_refresh_achievements()
	return vb


func _refresh_achievements() -> void:
	if _ach_container == null:
		return
	for child: Node in _ach_container.get_children():
		_ach_container.remove_child(child)
		child.queue_free()

	for ach: Dictionary in GameSettings.ACHIEVEMENTS:
		var aid: String = str(ach["id"])
		var unlocked: bool = bool(GameSettings.unlocked_achievements.get(aid, false))
		var cur: float = GameSettings.get_stat_progress_value(str(ach["stat"]))
		var tgt: float = float(ach["target"])

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _style_card)
		var m := MarginContainer.new()
		m.add_theme_constant_override("margin_left", 14)
		m.add_theme_constant_override("margin_right", 14)
		m.add_theme_constant_override("margin_top", 8)
		m.add_theme_constant_override("margin_bottom", 8)
		card.add_child(m)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		m.add_child(row)

		var badge := Label.new()
		badge.text = "[UNLOCKED]" if unlocked else "[LOCKED]"
		badge.custom_minimum_size = Vector2(96, 0)
		badge.modulate = Color(0.38, 1.0, 0.56) if unlocked else Color(0.60, 0.68, 0.78)
		row.add_child(badge)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var t_lbl := Label.new()
		t_lbl.text = "%s  (+%d pt)" % [str(ach["title"]), int(ach["reward_pts"])]
		t_lbl.add_theme_font_size_override("font_size", 15)
		info.add_child(t_lbl)
		var d_lbl := Label.new()
		d_lbl.text = "%s  (%d / %d)" % [str(ach["desc"]), mini(int(cur), int(tgt)), int(tgt)]
		d_lbl.add_theme_font_size_override("font_size", 12)
		d_lbl.modulate = Color(0.76, 0.84, 0.94)
		info.add_child(d_lbl)
		row.add_child(info)

		var pb := ProgressBar.new()
		pb.custom_minimum_size = Vector2(130, 14)
		pb.max_value = maxf(tgt, 1.0)
		pb.value = minf(cur, tgt)
		pb.show_percentage = false
		row.add_child(pb)

		_ach_container.add_child(card)


func _build_garage_page() -> Control:
	var vb := _make_page_header("Car Configuration & Performance Upgrades")
	var paint_row := HBoxContainer.new()
	paint_row.add_theme_constant_override("separation", 8)
	var paints: Array[Array] = [
		["Blue", Color(0.14, 0.48, 0.98), Color(0.08, 0.16, 0.30)],
		["Red", Color(0.95, 0.18, 0.22), Color(0.22, 0.06, 0.08)],
		["Lime", Color(0.22, 0.92, 0.32), Color(0.06, 0.20, 0.10)],
		["Gold", Color(0.98, 0.72, 0.12), Color(0.22, 0.14, 0.04)],
		["Purple", Color(0.62, 0.24, 0.98), Color(0.14, 0.06, 0.22)],
		["White", Color(0.94, 0.96, 1.0), Color(0.15, 0.20, 0.28)],
	]
	for p: Array in paints:
		var pb := _make_btn(str(p[0]), false)
		var bc: Color = p[1]
		var ac: Color = p[2]
		pb.pressed.connect(func() -> void:
			GameSettings.car_config["body_color"] = bc
			GameSettings.car_config["accent_color"] = ac
			GameSettings.car_config_changed.emit()
			GameSettings.save_all()
			_show_toast("Paint changed to %s!" % str(p[0]))
		)
		paint_row.add_child(pb)
	vb.add_child(paint_row)

	var upg_hdr := HBoxContainer.new()
	var ul := Label.new()
	ul.text = "Performance Upgrades (Max Tier 5)"
	ul.add_theme_font_size_override("font_size", 18)
	ul.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	upg_hdr.add_child(ul)
	_garage_points_label = Label.new()
	_garage_points_label.modulate = Color(1.0, 0.86, 0.24)
	upg_hdr.add_child(_garage_points_label)
	vb.add_child(upg_hdr)

	var upg_defs: Array[Array] = [
		["upg_engine", "Engine & Top Speed"],
		["upg_boost", "Turbo Boost & Efficiency"],
		["upg_handling", "Grip & Handling"],
		["upg_bumper", "Impact Bumper Power"],
		["upg_air", "Air Control & Dodge"],
	]
	for u: Array in upg_defs:
		var ukey: String = str(u[0])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		var lbl := Label.new()
		lbl.text = str(u[1])
		lbl.custom_minimum_size = Vector2(230, 0)
		row.add_child(lbl)
		var lv := Label.new()
		lv.custom_minimum_size = Vector2(100, 0)
		row.add_child(lv)
		var b := _make_btn("Upgrade", true)
		b.pressed.connect(func() -> void:
			if GameSettings.buy_upgrade(ukey):
				_sound.play_boost_pad()
				_refresh_progress()
		)
		row.add_child(b)
		_garage_upgrade_labels[ukey] = lv
		_garage_upgrade_btns[ukey] = b
		vb.add_child(row)

	var note := Label.new()
	note.text = "Tip: Open Pause Menu → Car & Upgrades inside a match for live chassis tuning sliders (Suspension, Ride Height, Steering, Grip, Jump Power)!"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.modulate = Color(0.75, 0.85, 0.96)
	vb.add_child(note)

	vb.add_child(HSeparator.new())
	var cos_hdr := Label.new()
	cos_hdr.text = "Cosmetics (Body Style, Decals, Goal Explosions & Boost Trails)"
	cos_hdr.add_theme_font_size_override("font_size", 17)
	cos_hdr.modulate = Color(0.48, 0.90, 1.0)
	vb.add_child(cos_hdr)
	var cos_defs: Array[Array] = [
		["body_style", "Car Body:", GameSettings.CAR_BODY_STYLES],
		["decal_style", "Hood Decal:", GameSettings.CAR_DECALS],
		["goal_explosion", "Goal Explosion:", GameSettings.GOAL_EXPLOSIONS],
		["boost_trail", "Boost Trail:", GameSettings.BOOST_TRAILS],
	]
	for cd: Array in cos_defs:
		var ckey: String = str(cd[0])
		var row_c := HBoxContainer.new()
		row_c.add_theme_constant_override("separation", 10)
		var cl := Label.new()
		cl.text = str(cd[1])
		cl.custom_minimum_size = Vector2(150, 0)
		row_c.add_child(cl)
		var opt := OptionButton.new()
		opt.focus_mode = Control.FOCUS_NONE
		opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for item_s: String in (cd[2] as Array):
			opt.add_item(item_s)
		opt.selected = clampi(int(GameSettings.car_config.get(ckey, 0)), 0, (cd[2] as Array).size() - 1)
		opt.item_selected.connect(func(idx: int) -> void:
			GameSettings.car_config[ckey] = idx
			GameSettings.car_config_changed.emit()
			GameSettings.save_all()
			FirebaseAuth.queue_profile_sync()
		)
		row_c.add_child(opt)
		vb.add_child(row_c)

	_refresh_garage_upgrades()
	return vb


func _build_leaderboard_page() -> Control:
	var vb := _make_page_header("Global Leaderboards & Rank Tiers")
	var my_rank: Dictionary = GameSettings.get_rank_tier(GameSettings.total_xp)
	var hdr := Label.new()
	hdr.text = "Your Rank: %s  (%d XP  ·  Lv.%d)  —  Bronze → Silver → Gold → Platinum → Diamond → Champion" % [str(my_rank["name"]), GameSettings.total_xp, GameSettings.get_level_from_xp(GameSettings.total_xp)]
	hdr.modulate = my_rank["color"] as Color
	hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(hdr)
	var ref_btn := _make_btn("Refresh Global Rankings", true)
	ref_btn.pressed.connect(func() -> void: FirebaseAuth.fetch_leaderboard())
	vb.add_child(ref_btn)
	_leaderboard_box = VBoxContainer.new()
	_leaderboard_box.add_theme_constant_override("separation", 6)
	vb.add_child(_leaderboard_box)
	return vb


func _on_leaderboard_loaded(entries: Array[Dictionary]) -> void:
	if _leaderboard_box == null:
		return
	for c: Node in _leaderboard_box.get_children():
		_leaderboard_box.remove_child(c)
		c.queue_free()
	if entries.is_empty():
		var empty := Label.new()
		empty.text = "Sign in to load the live global leaderboard."
		empty.modulate = Color(0.76, 0.84, 0.94)
		_leaderboard_box.add_child(empty)
		return
	var rank_n: int = 0
	for e: Dictionary in entries:
		rank_n += 1
		var xp_v: int = int(e.get("xp", 0))
		var tier: Dictionary = GameSettings.get_rank_tier(xp_v)
		var lbl := Label.new()
		lbl.text = "#%d   %s   [%s]   —   Lv.%d  |  %d XP" % [rank_n, str(e.get("displayName", "Player")), str(tier["name"]), int(e.get("level", 1)), xp_v]
		lbl.modulate = tier["color"] as Color
		_leaderboard_box.add_child(lbl)


func _on_cloud_rooms_loaded(rooms: Array[Dictionary]) -> void:
	if _cloud_rooms_box == null:
		return
	for c: Node in _cloud_rooms_box.get_children():
		_cloud_rooms_box.remove_child(c)
		c.queue_free()
	if rooms.is_empty():
		var empty := Label.new()
		empty.text = "No active global rooms listed yet."
		empty.add_theme_font_size_override("font_size", 12)
		empty.modulate = Color(0.68, 0.76, 0.88)
		_cloud_rooms_box.add_child(empty)
		return
	for r: Dictionary in rooms:
		var r_row := HBoxContainer.new()
		r_row.add_theme_constant_override("separation", 8)
		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.text = "[%s] %s (%dv%d) — Host: %s | %s" % ["PRIV" if bool(r.get("isPrivate", false)) else "PUB", str(r.get("name", "Room")), int(r.get("teamSize", 1)), int(r.get("teamSize", 1)), str(r.get("hostName", "Host")), str(r.get("region", "Asia"))]
		r_row.add_child(lbl)
		var rip: String = str(r.get("ip", ""))
		var rport: int = int(r.get("port", NetworkManager.DEFAULT_PORT))
		var b_join := _make_btn("Join", true)
		b_join.pressed.connect(func() -> void:
			_network.join_room(rip, rport, "")
		)
		r_row.add_child(b_join)
		_cloud_rooms_box.add_child(r_row)


func _build_tournament_page() -> Control:
	var vb := _make_page_header("Tournament Cup — 8-Team Knockout Bracket")
	_tournament_box = VBoxContainer.new()
	_tournament_box.add_theme_constant_override("separation", 10)
	vb.add_child(_tournament_box)
	_refresh_tournament_ui()
	return vb


func _refresh_tournament_ui() -> void:
	if _tournament_box == null:
		return
	for c: Node in _tournament_box.get_children():
		_tournament_box.remove_child(c)
		c.queue_free()
	var tr := Label.new()
	tr.text = "Cup Trophies Won: %d  🏆" % GameSettings.tournament_trophies
	tr.add_theme_font_size_override("font_size", 18)
	tr.modulate = Color(1.0, 0.84, 0.24)
	_tournament_box.add_child(tr)
	if not GameSettings.tournament_active:
		var info := Label.new()
		info.text = "Win 3 knockout rounds (Quarter-Final → Semi-Final → Grand Final) to claim the RaceBall Cup (+500 XP, +5 Upgrade Pts)!"
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_tournament_box.add_child(info)
		var start_btn := _make_btn("Start New 8-Team Cup", true)
		start_btn.pressed.connect(func() -> void:
			GameSettings.start_new_tournament()
			_refresh_tournament_ui()
		)
		_tournament_box.add_child(start_btn)
	else:
		var rname: String = "Quarter-Final" if GameSettings.tournament_round == 0 else ("Semi-Final" if GameSettings.tournament_round == 1 else "Grand Final")
		var round_lbl := Label.new()
		round_lbl.text = "Current Round: %s   (Difficulty: %s)" % [rname, "Easy" if GameSettings.tournament_round == 0 else ("Normal" if GameSettings.tournament_round == 1 else "Pro")]
		round_lbl.modulate = Color(0.45, 0.90, 1.0)
		_tournament_box.add_child(round_lbl)
		var play_btn := _make_btn("Play %s Match" % rname, true)
		play_btn.pressed.connect(func() -> void:
			GameSettings.spectate_mode = false
			_launch_arena("vs_ai", clampi(GameSettings.tournament_round, 0, 2), false)
		)
		_tournament_box.add_child(play_btn)


func _refresh_garage_upgrades() -> void:
	if _garage_points_label != null:
		_garage_points_label.text = "Points: %d  |  XP: %d" % [GameSettings.upgrade_points, GameSettings.total_xp]
	for k: String in _garage_upgrade_labels.keys():
		var lvl: int = int(GameSettings.car_config.get(k, 1))
		var lbl: Label = _garage_upgrade_labels[k]
		var btn: Button = _garage_upgrade_btns[k]
		lbl.text = "Tier %d / 5" % lvl
		if lvl >= 5:
			btn.text = "MAXED"
			btn.disabled = true
		else:
			var cost: int = GameSettings.get_upgrade_cost(lvl)
			btn.text = "Upgrade (%d pt)" % cost
			btn.disabled = GameSettings.upgrade_points < cost


func _build_settings_page() -> Control:
	var vb := _make_page_header("Settings")
	var btn_open_note := Label.new()
	btn_open_note.text = "Quick Graphics, Audio, Display & Controls settings (also accessible mid-match via Pause Menu [Esc]):"
	btn_open_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(btn_open_note)

	var q_row := HFlowContainer.new()
	q_row.add_theme_constant_override("h_separation", 8)
	q_row.add_theme_constant_override("v_separation", 8)
	var ql := Label.new()
	ql.text = "Graphics Quality:"
	ql.custom_minimum_size = Vector2(150, 0)
	q_row.add_child(ql)
	var q_btns: Array[Button] = []
	for pair: Array in [["Low", 0], ["Medium", 1], ["High", 2], ["Ultra", 3]]:
		var preset: int = int(pair[1])
		var qb := _make_btn(str(pair[0]), preset == int(GameSettings.graphics["quality"]))
		qb.custom_minimum_size = Vector2(88, 38)
		qb.pressed.connect(func() -> void:
			GameSettings.apply_quality_preset(preset)
			for i in range(q_btns.size()):
				q_btns[i].add_theme_stylebox_override("normal", _style_btn_primary if i == preset else _style_btn)
			_show_toast("Graphics preset set to %s" % str(pair[0]))
		)
		q_btns.append(qb)
		q_row.add_child(qb)
	vb.add_child(q_row)

	var mute_cb := CheckButton.new()
	mute_cb.text = "Mute All Audio"
	mute_cb.button_pressed = bool(GameSettings.audio["muted"])
	mute_cb.toggled.connect(func(v: bool) -> void:
		GameSettings.audio["muted"] = v
		GameSettings.apply_audio()
		GameSettings.save_all()
	)
	vb.add_child(mute_cb)

	var vsync_cb := CheckButton.new()
	vsync_cb.text = "VSync"
	vsync_cb.button_pressed = bool(GameSettings.display["vsync"])
	vsync_cb.toggled.connect(func(v: bool) -> void:
		GameSettings.display["vsync"] = v
		GameSettings.apply_display()
		GameSettings.save_all()
	)
	vb.add_child(vsync_cb)

	var fps_cb := CheckButton.new()
	fps_cb.text = "Show FPS Counter"
	fps_cb.button_pressed = bool(GameSettings.display["show_fps"])
	fps_cb.toggled.connect(func(v: bool) -> void:
		GameSettings.display["show_fps"] = v
		GameSettings.settings_changed.emit()
		GameSettings.save_all()
	)
	vb.add_child(fps_cb)

	var res_opt := OptionButton.new()
	var is_mob: bool = OS.has_feature("mobile")
	var d_row := HFlowContainer.new()
	d_row.add_theme_constant_override("h_separation", 8)
	d_row.add_theme_constant_override("v_separation", 8)
	var dl := Label.new()
	dl.text = "Display Mode:"
	dl.custom_minimum_size = Vector2(150, 0)
	d_row.add_child(dl)
	var d_btns: Array[Button] = []
	var cur_d_mode: int = clampi(int(GameSettings.display.get("window_mode", 0)), 0, 2)
	for pair: Array in [["Windowed", 0], ["Borderless", 1], ["Fullscreen", 2]]:
		var m_idx: int = int(pair[1])
		var db := _make_btn(str(pair[0]), m_idx == cur_d_mode)
		db.custom_minimum_size = Vector2(114, 38)
		db.clip_text = false
		db.disabled = is_mob
		db.pressed.connect(func() -> void:
			GameSettings.display["window_mode"] = m_idx
			GameSettings.apply_display()
			GameSettings.save_all()
			for i in range(d_btns.size()):
				d_btns[i].add_theme_stylebox_override("normal", _style_btn_primary if i == m_idx else _style_btn)
			res_opt.disabled = is_mob or (m_idx != 0)
			_show_toast("Display mode set to %s" % str(pair[0]))
		)
		d_btns.append(db)
		d_row.add_child(db)
	vb.add_child(d_row)

	var res_row := HBoxContainer.new()
	res_row.add_theme_constant_override("separation", 10)
	var rl_lbl := Label.new()
	rl_lbl.text = "Game Resolution:"
	rl_lbl.custom_minimum_size = Vector2(150, 0)
	res_row.add_child(rl_lbl)
	res_opt.focus_mode = Control.FOCUS_NONE
	res_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	res_opt.disabled = is_mob or (cur_d_mode != 0)
	for rp: Dictionary in GameSettings.RESOLUTION_PRESETS:
		res_opt.add_item(str(rp["label"]))
	res_opt.selected = clampi(int(GameSettings.display.get("resolution_idx", 3)), 0, GameSettings.RESOLUTION_PRESETS.size() - 1)
	res_opt.item_selected.connect(func(idx: int) -> void:
		GameSettings.display["resolution_idx"] = idx
		GameSettings.apply_display()
		GameSettings.save_all()
		_show_toast("Resolution updated!")
	)
	res_row.add_child(res_opt)
	vb.add_child(res_row)
	if is_mob:
		var mob_note := Label.new()
		mob_note.text = "On Android, use Render Scale / Quality Preset above to adjust sharpness & FPS."
		mob_note.add_theme_font_size_override("font_size", 11)
		mob_note.modulate = Color(0.75, 0.85, 0.96)
		mob_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(mob_note)

	var sens_row := HBoxContainer.new()
	sens_row.add_theme_constant_override("separation", 10)
	var sl_lbl := Label.new()
	sl_lbl.text = "Steering Sensitivity:"
	sl_lbl.custom_minimum_size = Vector2(180, 0)
	sens_row.add_child(sl_lbl)
	var sens_slider := HSlider.new()
	sens_slider.min_value = 0.5
	sens_slider.max_value = 2.0
	sens_slider.step = 0.05
	sens_slider.value = float(GameSettings.controls.get("steer_sensitivity", 1.10))
	sens_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var sens_val := Label.new()
	sens_val.text = "%.2fx" % sens_slider.value
	sens_slider.value_changed.connect(func(v: float) -> void:
		sens_val.text = "%.2fx" % v
		GameSettings.controls["steer_sensitivity"] = v
		GameSettings.car_config_changed.emit()
		GameSettings.save_all()
	)
	sens_row.add_child(sens_slider)
	sens_row.add_child(sens_val)
	vb.add_child(sens_row)

	var cam_sens_row := HBoxContainer.new()
	cam_sens_row.add_theme_constant_override("separation", 10)
	var csl_lbl := Label.new()
	csl_lbl.text = "Camera Sensitivity:"
	csl_lbl.custom_minimum_size = Vector2(180, 0)
	cam_sens_row.add_child(csl_lbl)
	var cam_slider := HSlider.new()
	cam_slider.min_value = 0.5
	cam_slider.max_value = 2.0
	cam_slider.step = 0.05
	cam_slider.value = float(GameSettings.controls.get("camera_sensitivity", 1.0))
	cam_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cam_val := Label.new()
	cam_val.text = "%.2fx" % cam_slider.value
	cam_slider.value_changed.connect(func(v: float) -> void:
		cam_val.text = "%.2fx" % v
		GameSettings.controls["camera_sensitivity"] = v
		GameSettings.save_all()
	)
	cam_sens_row.add_child(cam_slider)
	cam_sens_row.add_child(cam_val)
	vb.add_child(cam_sens_row)

	var btn_reset_ctrl := _make_btn("Reset Controls to Default", false)
	btn_reset_ctrl.pressed.connect(func() -> void:
		GameSettings.reset_controls_to_default()
		_show_toast("Controls reset to defaults.")
	)
	vb.add_child(btn_reset_ctrl)

	vb.add_child(HSeparator.new())
	var upd_row := HBoxContainer.new()
	upd_row.add_theme_constant_override("separation", 10)
	var btn_check_upd := _make_btn("Check for Updates", true)
	btn_check_upd.pressed.connect(func() -> void:
		if _update_status_lbl != null:
			_update_status_lbl.text = "Checking GitHub Releases..."
		_updater.check_now()
	)
	upd_row.add_child(btn_check_upd)
	_update_status_lbl = Label.new()
	_update_status_lbl.text = "Current version: %s" % GameSettings.APP_VERSION
	_update_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	upd_row.add_child(_update_status_lbl)
	vb.add_child(upd_row)
	return vb


func _on_update_available(latest_tag: String, download_url: String) -> void:
	_update_url = download_url
	if _update_banner_btn != null:
		_update_banner_btn.text = "Update %s Available — Download" % latest_tag
		_update_banner_btn.reset_size()
		_update_banner_btn.visible = true
	if _content_panel != null:
		_content_panel.offset_top = 38.0
	if _update_status_lbl != null:
		_update_status_lbl.text = "New update %s is available!" % latest_tag
	_show_toast("Update %s is available on GitHub Releases!" % latest_tag)


func _build_info_page() -> Control:
	var vb := _make_page_header("Game Info")
	var txt := Label.new()
	txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	txt.text = """RaceBall %s — Controller-Friendly Arcade Car-Football

Objective:
Drive, jump, flip, and boost your car to knock the giant ball into the opponent's goal before the 5:00 clock runs out. Tied games enter Sudden-Death Overtime!

Controls (PC & Gamepad):
• Throttle: W / Up / Right Trigger (Axis 5)
• Reverse / Brake: S / Down / Left Trigger (Axis 4)
• Steer: A / D / Left Stick X
• Jump / Double-Jump Flip: Space / A (Cross)
• Boost: Shift / E / B (Circle) / RB (R1)
• Powerslide / Air Roll: Ctrl / Q / X (Square) / LB (L1)
• Ball Cam Toggle: F / C / Y (Triangle)
• FPP / TPP View Toggle: V / R3 (Right Stick Press) / HUD Button
• Manual Camera Look: RMB Drag (Mouse) / Right Stick / I,J,K,L / Touch Swipe
• Recenter Camera: N / Middle Mouse
• Kickoff Reset: R / Back (Select)
• Pause Menu: Esc / Start

Local 2P (Orange Car):
• Drive: Arrow Keys • Jump: Enter • Boost: / • Drift: .

Mobile Controls:
• Touch overlay with Virtual Joystick & action buttons auto-appears on touchscreens when no gamepad is connected, and auto-hides when a controller is plugged in.""" % GameSettings.APP_VERSION
	vb.add_child(txt)
	return vb


func _build_credits_page() -> Control:
	var vb := _make_page_header("Credits")
	var txt := Label.new()
	txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	txt.text = """RaceBall
Arcade Car-Football Arena

Creator & Lead Developer:
• Sidharth Prem

Built With:
• Godot Engine 4.7.2 (Forward+ / D3D12)
• Jolt Physics 3D Engine
• ENet UDP Networking (LAN Multiplayer & Room Discovery)
• Procedural In-Memory Audio Synthesizer (AudioStreamWAV)
• Custom @tool Stadium Pitch Builder

Special Thanks:
• The open-source Godot Engine & Jolt Physics communities.
• Everyone playtesting RaceBall on PC, Gamepad, and Android.

Copyright © 2026 Sidharth Prem"""
	vb.add_child(txt)
	return vb


func _build_terms_page() -> Control:
	var vb := _make_page_header("Terms & Conditions")
	var txt := Label.new()
	txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	txt.text = """Terms & Conditions — RaceBall (%s)

1. Accounts & Cloud Sync:
RaceBall uses secure cloud authentication and storage so your player name, XP, level, upgrades, stats, and achievements sync across your devices only after you sign in. Public cards expose only your Display Name, Level, XP, and Friend Code.

2. Fair Play, Bans & Appeals:
Cheating, hacking, bot attacks, or abusive behavior in Single Player or Multiplayer may result in an account ban issued by the developer admin. Banned players may submit a polite unban appeal from the Account screen for admin review.

3. Local Data & LAN Multiplayer:
Settings, display preferences, and manual offline save slots are stored locally in user://. LAN rooms use direct peer-to-peer UDP connections. Only connect with hosts you trust.

4. Software License & Warranty:
RaceBall is provided "as is" without warranties of any kind.

Copyright © 2026 Sidharth Prem""" % GameSettings.APP_VERSION
	vb.add_child(txt)
	return vb
