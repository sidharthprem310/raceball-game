class_name LoadingScreen
extends Control
## Dynamic animated RaceBall loading screen with a live stylized mini-match clip,
## rotating gameplay tips, and threaded async loading into the Home Screen.

@export var next_scene_path: String = "res://scenes/home_screen.tscn"
@export var min_display_seconds: float = 2.6

var _elapsed: float = 0.0
var _progress: float = 0.0
var _tip_index: int = 0
var _load_started: bool = false

var _tips: Array[String] = [
	"TIP: Press F or Y (Triangle) to toggle between Ball Cam and Car Cam!",
	"TIP: Hold Drift (Q / Ctrl / LB) while airborne to perform Barrel Air Rolls!",
	"TIP: Double-jump with a direction within 1.25s to unleash a Power Dodge Flip!",
	"TIP: Curved corner ramps let you drive up the wall and center the ball!",
	"TIP: Spend Upgrade Points in the Garage to tune your car's real physics!",
]

var _clip_canvas: Control
var _progress_bar: ProgressBar
var _status_label: Label
var _tip_label: Label


func _ready() -> void:
	_build_ui()
	var err: Error = ResourceLoader.load_threaded_request(next_scene_path)
	if err == OK:
		_load_started = true


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.04, 0.07, 0.13, 1.0)
	add_child(bg)

	var vbox := VBoxContainer.new()
	vbox.set_anchors_preset(Control.PRESET_CENTER)
	vbox.offset_left = -380.0
	vbox.offset_right = 380.0
	vbox.offset_top = -240.0
	vbox.offset_bottom = 240.0
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 18)
	add_child(vbox)

	var hdr_row := HBoxContainer.new()
	hdr_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hdr_row.add_theme_constant_override("separation", 16)
	var logo_tex := load("res://assets/raceball_logo.png") as Texture2D
	if logo_tex != null:
		var logo_rect := TextureRect.new()
		logo_rect.texture = logo_tex
		logo_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo_rect.custom_minimum_size = Vector2(76, 76)
		hdr_row.add_child(logo_rect)
	var title_v := VBoxContainer.new()
	title_v.alignment = BoxContainer.ALIGNMENT_CENTER
	var title := Label.new()
	title.text = "RACEBALL"
	title.add_theme_font_size_override("font_size", 50)
	title.modulate = Color(0.32, 0.76, 1.0)
	title_v.add_child(title)
	var subtitle := Label.new()
	subtitle.text = "ARCADE CAR-FOOTBALL ARENA"
	subtitle.add_theme_font_size_override("font_size", 14)
	subtitle.modulate = Color(1.0, 0.62, 0.20)
	title_v.add_child(subtitle)
	hdr_row.add_child(title_v)
	vbox.add_child(hdr_row)

	# Dynamic animated game clip showcase frame
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(720, 220)
	var fstyle := StyleBoxFlat.new()
	fstyle.bg_color = Color(0.07, 0.12, 0.20, 1.0)
	fstyle.border_color = Color(0.24, 0.62, 1.0, 0.8)
	fstyle.set_border_width_all(2)
	fstyle.set_corner_radius_all(14)
	frame.add_theme_stylebox_override("panel", fstyle)
	vbox.add_child(frame)

	_clip_canvas = Control.new()
	_clip_canvas.custom_minimum_size = Vector2(716, 216)
	_clip_canvas.draw.connect(_draw_dynamic_clip)
	frame.add_child(_clip_canvas)

	_progress_bar = ProgressBar.new()
	_progress_bar.custom_minimum_size = Vector2(0, 18)
	_progress_bar.max_value = 100.0
	_progress_bar.value = 0.0
	_progress_bar.show_percentage = false
	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color(0.09, 0.14, 0.24, 1.0)
	bar_bg.set_corner_radius_all(8)
	var bar_fill := StyleBoxFlat.new()
	bar_fill.bg_color = Color(0.20, 0.72, 1.0, 1.0)
	bar_fill.set_corner_radius_all(8)
	_progress_bar.add_theme_stylebox_override("background", bar_bg)
	_progress_bar.add_theme_stylebox_override("fill", bar_fill)
	vbox.add_child(_progress_bar)

	_status_label = Label.new()
	_status_label.text = "Warming up stadium floodlights... 0%"
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.modulate = Color(0.84, 0.90, 0.98)
	vbox.add_child(_status_label)

	_tip_label = Label.new()
	_tip_label.text = _tips[0]
	_tip_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_label.add_theme_font_size_override("font_size", 14)
	_tip_label.modulate = Color(1.0, 0.86, 0.34)
	vbox.add_child(_tip_label)


func _process(delta: float) -> void:
	_elapsed += delta
	if _clip_canvas != null:
		_clip_canvas.queue_redraw()

	var new_tip: int = int(floorf(_elapsed / 2.4)) % _tips.size()
	if new_tip != _tip_index:
		_tip_index = new_tip
		_tip_label.text = _tips[_tip_index]

	var load_pct: float = 1.0
	var status: int = ResourceLoader.THREAD_LOAD_LOADED
	if _load_started:
		var prog_arr: Array = []
		status = ResourceLoader.load_threaded_get_status(next_scene_path, prog_arr)
		if prog_arr.size() > 0:
			load_pct = float(prog_arr[0])

	var time_pct: float = clampf(_elapsed / min_display_seconds, 0.0, 1.0)
	_progress = minf(time_pct, load_pct if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS else 1.0)
	_progress_bar.value = _progress * 100.0
	_status_label.text = "Loading Arena... %d%%" % int(roundf(_progress * 100.0))

	if _elapsed >= min_display_seconds and status != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		if _load_started and status == ResourceLoader.THREAD_LOAD_LOADED:
			var packed := ResourceLoader.load_threaded_get(next_scene_path) as PackedScene
			if packed != null:
				get_tree().change_scene_to_packed(packed)
				return
		get_tree().change_scene_to_file(next_scene_path)


func _draw_dynamic_clip() -> void:
	var w: float = _clip_canvas.size.x
	var h: float = _clip_canvas.size.y
	# Mowed turf stripes
	var stripe_w: float = w / 10.0
	for i in range(10):
		var col: Color = Color(0.10, 0.34, 0.20) if i % 2 == 0 else Color(0.13, 0.42, 0.24)
		_clip_canvas.draw_rect(Rect2(float(i) * stripe_w, 0.0, stripe_w + 1.0, h), col)

	# Pitch markings & glowing goals
	_clip_canvas.draw_line(Vector2(w * 0.5, 10.0), Vector2(w * 0.5, h - 10.0), Color(0.95, 0.98, 1.0, 0.7), 3.0)
	_clip_canvas.draw_arc(Vector2(w * 0.5, h * 0.5), 42.0, 0.0, TAU, 36, Color(0.95, 0.98, 1.0, 0.7), 3.0)
	_clip_canvas.draw_rect(Rect2(0.0, h * 0.30, 14.0, h * 0.40), Color(0.18, 0.56, 1.0, 0.9))
	_clip_canvas.draw_rect(Rect2(w - 14.0, h * 0.30, 14.0, h * 0.40), Color(1.0, 0.48, 0.12, 0.9))

	# Animated rally loop: Blue car chases & booms ball toward Orange goal while Orange defends
	var t: float = fmod(_elapsed * 0.55, 1.0)
	var ball_x: float = lerpf(w * 0.36, w - 34.0, smoothstep(0.32, 0.85, t))
	var ball_y: float = h * 0.5 + sin(t * TAU * 1.5) * 26.0
	var blue_x: float = lerpf(85.0, w * 0.56, smoothstep(0.0, 0.72, t))
	var blue_y: float = ball_y + sin(t * TAU) * 14.0
	var org_x: float = lerpf(w - 105.0, w * 0.68, sin(t * PI))
	var org_y: float = h * 0.5 - sin(t * TAU) * 22.0

	# Boost flame trail behind Blue car
	for k in range(5):
		var alpha: float = (1.0 - float(k) / 5.0) * 0.75
		_clip_canvas.draw_circle(Vector2(blue_x - 22.0 - float(k) * 11.0, blue_y), 9.0 - float(k) * 1.3, Color(1.0, 0.68, 0.16, alpha))

	# Blue car silhouette
	_clip_canvas.draw_rect(Rect2(blue_x - 22.0, blue_y - 12.0, 44.0, 24.0), Color(0.14, 0.50, 1.0))
	_clip_canvas.draw_rect(Rect2(blue_x - 6.0, blue_y - 8.0, 16.0, 16.0), Color(0.08, 0.16, 0.28))

	# Orange car silhouette
	_clip_canvas.draw_rect(Rect2(org_x - 22.0, org_y - 12.0, 44.0, 24.0), Color(1.0, 0.46, 0.10))
	_clip_canvas.draw_rect(Rect2(org_x - 10.0, org_y - 8.0, 16.0, 16.0), Color(0.24, 0.12, 0.04))

	# Ball glow & core
	_clip_canvas.draw_circle(Vector2(ball_x, ball_y), 20.0, Color(0.24, 0.88, 1.0, 0.25))
	_clip_canvas.draw_circle(Vector2(ball_x, ball_y), 13.0, Color(0.95, 0.98, 1.0))
	_clip_canvas.draw_arc(Vector2(ball_x, ball_y), 13.0, _elapsed * 5.0, _elapsed * 5.0 + PI, 16, Color(0.18, 0.82, 1.0), 3.0)

	# Goal flash ripple
	if t > 0.82:
		var u: float = (t - 0.82) / 0.18
		_clip_canvas.draw_arc(Vector2(w - 16.0, h * 0.5), 24.0 + u * 140.0, 0.0, TAU, 36, Color(0.28, 0.76, 1.0, 1.0 - u), 5.0)
