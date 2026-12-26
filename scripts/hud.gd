class_name GameHUD
extends CanvasLayer
## Upgraded HUD displaying Scoreboard, Match Clock, BoostMeter, Speedometer,
## Mode Badge, XP/Upgrade Points, FPS counter, Goal Banner, and Pause button.

signal pause_requested
signal view_toggle_requested

var _arena: Node
var _car: ArcadeCar
var _is_fpp: bool = false
var _ball_cam_active: bool = true
var _banner_timer: float = 0.0
var _boost_fill_style: StyleBoxFlat
var _speed_label: Label
var _fps_label: Label
var _mode_label: Label
var _view_button: Button
var _pause_button: Button
var _restart_button: Button
var _ach_toast: Label
var _ach_timer: float = 0.0

@onready var score_blue_label: Label = $Scoreboard/Row/BlueBox/BlueScore
@onready var score_orange_label: Label = $Scoreboard/Row/OrangeBox/OrangeScore
@onready var blue_box: PanelContainer = $Scoreboard/Row/BlueBox
@onready var orange_box: PanelContainer = $Scoreboard/Row/OrangeBox
@onready var clock_label: Label = $Scoreboard/Row/ClockBox/ClockLabel
@onready var boost_bar: ProgressBar = $BoostMeter/Margin/VBox/Bar
@onready var boost_value_label: Label = $BoostMeter/Margin/VBox/Header/ValueLabel
@onready var cam_badge_label: Label = $TopRightPanel/CamLabel
@onready var banner_label: Label = $BannerLabel
@onready var touch_controls: TouchControlsOverlay = $TouchControls
@onready var touch_toggle_button: Button = $TopLeftControls/TouchToggleButton
@onready var reset_button: Button = $TopLeftControls/ResetButton
@onready var top_left_controls: HBoxContainer = $TopLeftControls


func _ready() -> void:
	if banner_label != null:
		banner_label.visible = false
	if touch_toggle_button != null:
		touch_toggle_button.pressed.connect(_on_touch_toggle_pressed)
	if reset_button != null:
		reset_button.pressed.connect(_on_reset_pressed)
	_setup_boost_bar_style()
	_setup_extra_hud_widgets()
	GameSettings.settings_changed.connect(_apply_hud_prefs)
	GameSettings.team_colors_changed.connect(_apply_team_colors)
	GameSettings.achievement_unlocked.connect(_on_achievement_unlocked)
	_apply_hud_prefs()
	_apply_team_colors()


func _apply_team_colors() -> void:
	if blue_box != null:
		var sb_a := StyleBoxFlat.new()
		sb_a.bg_color = GameSettings.team_a_color
		sb_a.set_corner_radius_all(8)
		blue_box.add_theme_stylebox_override("panel", sb_a)
	if orange_box != null:
		var sb_b := StyleBoxFlat.new()
		sb_b.bg_color = GameSettings.team_b_color
		sb_b.set_corner_radius_all(8)
		orange_box.add_theme_stylebox_override("panel", sb_b)


func _setup_boost_bar_style() -> void:
	if boost_bar == null:
		return
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.13, 0.22, 0.92)
	bg.set_corner_radius_all(6)
	_boost_fill_style = StyleBoxFlat.new()
	_boost_fill_style.bg_color = Color(1.0, 0.80, 0.16, 1.0)
	_boost_fill_style.set_corner_radius_all(6)
	boost_bar.add_theme_stylebox_override("background", bg)
	boost_bar.add_theme_stylebox_override("fill", _boost_fill_style)


func _setup_extra_hud_widgets() -> void:
	if top_left_controls != null:
		_pause_button = Button.new()
		_pause_button.text = "Menu [Esc]"
		_pause_button.focus_mode = Control.FOCUS_NONE
		_pause_button.pressed.connect(func() -> void: pause_requested.emit())
		top_left_controls.add_child(_pause_button)
		top_left_controls.move_child(_pause_button, 0)

		_restart_button = Button.new()
		_restart_button.text = "Restart"
		_restart_button.focus_mode = Control.FOCUS_NONE
		_restart_button.pressed.connect(func() -> void:
			if _arena != null:
				_arena.call("restart_match")
		)
		top_left_controls.add_child(_restart_button)
		top_left_controls.move_child(_restart_button, 1)

	# Achievement unlock toast banner
	_ach_toast = Label.new()
	_ach_toast.visible = false
	_ach_toast.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_ach_toast.offset_top = 74.0
	_ach_toast.offset_bottom = 104.0
	_ach_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ach_toast.add_theme_font_size_override("font_size", 18)
	_ach_toast.modulate = Color(1.0, 0.88, 0.24)
	add_child(_ach_toast)

	# Speedometer badge tucked cleanly above BoostMeter
	_speed_label = Label.new()
	_speed_label.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_speed_label.offset_left = -224.0
	_speed_label.offset_right = -18.0
	_speed_label.offset_top = -112.0
	_speed_label.offset_bottom = -86.0
	_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_speed_label.add_theme_font_size_override("font_size", 18)
	_speed_label.modulate = Color(0.75, 0.92, 1.0)
	_speed_label.text = "0 KM/H"
	add_child(_speed_label)

	# FPP/TPP view toggle pill right under mode badge
	_view_button = Button.new()
	_view_button.text = "TPP View [V]"
	_view_button.focus_mode = Control.FOCUS_NONE
	_view_button.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_view_button.offset_left = -152.0
	_view_button.offset_right = -16.0
	_view_button.offset_top = 86.0
	_view_button.offset_bottom = 114.0
	_view_button.pressed.connect(func() -> void: view_toggle_requested.emit())
	add_child(_view_button)

	# Mode badge under top-right cam badge
	_mode_label = Label.new()
	_mode_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_mode_label.offset_left = -210.0
	_mode_label.offset_right = -16.0
	_mode_label.offset_top = 58.0
	_mode_label.offset_bottom = 82.0
	_mode_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_mode_label.add_theme_font_size_override("font_size", 13)
	_mode_label.modulate = Color(0.82, 0.88, 0.98)
	add_child(_mode_label)

	# Optional FPS counter
	_fps_label = Label.new()
	_fps_label.offset_left = 18.0
	_fps_label.offset_top = 58.0
	_fps_label.offset_right = 140.0
	_fps_label.offset_bottom = 82.0
	_fps_label.add_theme_font_size_override("font_size", 13)
	_fps_label.modulate = Color(0.45, 1.0, 0.62)
	add_child(_fps_label)


func _apply_hud_prefs() -> void:
	if _fps_label != null:
		_fps_label.visible = bool(GameSettings.display.get("show_fps", false))
	update_mode_badge(GameSettings.game_mode)


func update_mode_badge(mode_name: String) -> void:
	if _mode_label == null:
		return
	var ts: int = GameSettings.mp_team_size
	var role_lbl: String = GameSettings.get_role_string().to_upper()
	match mode_name:
		"free_play":
			_mode_label.text = "FREE PLAY  |  %s" % role_lbl
		"vs_ai":
			var d_name: String = "EASY" if GameSettings.ai_difficulty == 0 else ("NORMAL" if GameSettings.ai_difficulty == 1 else "PRO")
			_mode_label.text = "%dv%d vs AI (%s) · %s" % [ts, ts, d_name, role_lbl]
		"local_2p":
			_mode_label.text = "LOCAL 2P  |  %s" % role_lbl
		"lan":
			_mode_label.text = "PVP %dv%d  |  %s" % [ts, ts, role_lbl]
		_:
			_mode_label.text = "MODE: %s" % mode_name.to_upper()


func bind_game(arena: Node, car: ArcadeCar) -> void:
	_arena = arena
	_car = car
	if _car != null:
		if not _car.boost_changed.is_connected(update_boost):
			_car.boost_changed.connect(update_boost)
		if not _car.camera_mode_changed.is_connected(update_camera_mode):
			_car.camera_mode_changed.connect(update_camera_mode)
		update_boost(_car.boost_meter)
		update_camera_mode(_car.ball_cam_active)


func _process(delta: float) -> void:
	if _banner_timer > 0.0:
		_banner_timer -= delta
		if _banner_timer <= 0.0 and banner_label != null:
			banner_label.visible = false
	if _car != null and _speed_label != null:
		var kmh: int = int(roundf(_car.linear_velocity.length() * 3.6))
		_speed_label.text = "%d KM/H%s" % [kmh, "  SUPERSONIC" if _car.is_supersonic else ""]
		_speed_label.modulate = Color(1.0, 0.88, 0.25) if _car.is_supersonic else Color(0.75, 0.92, 1.0)
	if _fps_label != null and _fps_label.visible:
		_fps_label.text = "FPS: %d" % Engine.get_frames_per_second()
	if _ach_timer > 0.0:
		_ach_timer -= delta
		if _ach_timer <= 0.0 and _ach_toast != null:
			_ach_toast.visible = false


func _on_achievement_unlocked(_id: String, title: String, _desc: String, reward_pts: int, player_name: String) -> void:
	if _ach_toast == null:
		return
	_ach_toast.text = "%s UNLOCKED: %s  (+%d Upgrade Pt!)" % [player_name.to_upper(), title, reward_pts]
	_ach_toast.visible = true
	_ach_timer = 3.8


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_T and touch_controls != null:
			touch_controls.toggle_manual_override()


func update_score(blue: int, orange: int) -> void:
	if score_blue_label != null:
		score_blue_label.text = str(blue)
	if score_orange_label != null:
		score_orange_label.text = str(orange)


func update_clock(seconds: float, overtime: bool) -> void:
	if clock_label == null:
		return
	var safe_seconds: float = maxf(seconds, 0.0)
	var total: int = int(ceilf(safe_seconds)) if not overtime else int(floorf(safe_seconds))
	var mins: int = int(total / 60.0)
	var secs: int = total % 60
	var prefix: String = "+" if overtime else ""
	clock_label.text = "%s%d:%02d" % [prefix, mins, secs]
	clock_label.modulate = Color(1.0, 0.85, 0.25) if overtime else Color(0.95, 0.98, 1.0)


func update_boost(value: float) -> void:
	var clamped: float = clampf(value, 0.0, 100.0)
	if boost_bar != null:
		boost_bar.value = clamped
		if _boost_fill_style != null:
			_boost_fill_style.bg_color = Color(1.0, 0.42, 0.10).lerp(Color(1.0, 0.86, 0.20), clamped / 100.0)
	if boost_value_label != null:
		boost_value_label.text = str(int(roundf(clamped)))


func update_camera_mode(ball_cam_active: bool) -> void:
	_ball_cam_active = ball_cam_active
	_refresh_cam_labels()


func update_view_mode(is_fpp: bool) -> void:
	_is_fpp = is_fpp
	_refresh_cam_labels()


func _refresh_cam_labels() -> void:
	if cam_badge_label != null:
		if _is_fpp:
			cam_badge_label.text = "FPP HOOD [V]"
			cam_badge_label.modulate = Color(1.0, 0.86, 0.28)
		else:
			cam_badge_label.text = "BALL CAM [F/Y]" if _ball_cam_active else "CAR CAM [F/Y]"
			cam_badge_label.modulate = Color(0.45, 0.9, 1.0) if _ball_cam_active else Color(0.92, 0.94, 1.0)
	if _view_button != null:
		_view_button.text = "FPP -> TPP [V]" if _is_fpp else "TPP -> FPP [V]"


func show_banner(text: String, color: Color, duration: float) -> void:
	if banner_label == null:
		return
	banner_label.text = text
	banner_label.modulate = color
	banner_label.visible = true
	_banner_timer = duration


func hide_banner() -> void:
	_banner_timer = 0.0
	if banner_label != null:
		banner_label.visible = false


func _on_touch_toggle_pressed() -> void:
	if touch_controls != null:
		touch_controls.toggle_manual_override()


func _on_reset_pressed() -> void:
	if _arena != null:
		if _arena.get("is_match_over"):
			_arena.call("restart_match")
		else:
			_arena.call("reset_kickoff")
