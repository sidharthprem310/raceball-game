class_name TutorialOverlay
extends PanelContainer
## Interactive live tutorial checklist shown during Practice Match & Tutorials.
## Tracks real driving/ball actions and awards XP + Graduate achievement on completion.

var _steps: Array[Dictionary] = [
	{"id": "drive", "label": "Drive Forward [W / RT]", "done": false},
	{"id": "steer", "label": "Steer or Drift [A/D + Q/LB]", "done": false},
	{"id": "jump", "label": "Jump [Space / A]", "done": false},
	{"id": "dodge", "label": "Double-Jump / Flip [Jump x2]", "done": false},
	{"id": "boost", "label": "Use Rocket Boost [Shift / B / RB]", "done": false},
	{"id": "hit", "label": "Hit the Ball", "done": false},
	{"id": "goal", "label": "Score a Goal (Orange Net)", "done": false},
]

var _labels: Dictionary = {}
var _completed_all: bool = false
var _header_label: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_CENTER_LEFT)
	offset_left = 18.0
	offset_top = -150.0
	offset_right = 290.0
	offset_bottom = 130.0

	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.05, 0.09, 0.16, 0.84)
	bg.border_color = Color(0.24, 0.65, 1.0, 0.72)
	bg.set_border_width_all(2)
	bg.set_corner_radius_all(12)
	add_theme_stylebox_override("panel", bg)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	add_child(margin)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	margin.add_child(vb)

	_header_label = Label.new()
	_header_label.text = "TUTORIAL (0 / 7)"
	_header_label.add_theme_font_size_override("font_size", 16)
	_header_label.modulate = Color(0.42, 0.85, 1.0)
	vb.add_child(_header_label)
	vb.add_child(HSeparator.new())

	for step: Dictionary in _steps:
		var lbl := Label.new()
		lbl.text = "[ ] " + str(step["label"])
		lbl.add_theme_font_size_override("font_size", 13)
		lbl.modulate = Color(0.88, 0.92, 0.98)
		vb.add_child(lbl)
		_labels[str(step["id"])] = lbl


func mark_step(step_id: String) -> void:
	if _completed_all:
		return
	var done_count: int = 0
	var changed: bool = false
	for step: Dictionary in _steps:
		if str(step["id"]) == step_id and not bool(step["done"]):
			step["done"] = true
			changed = true
		if bool(step["done"]):
			done_count += 1
			var lbl: Label = _labels.get(str(step["id"])) as Label
			if lbl != null:
				lbl.text = "[OK] " + str(step["label"])
				lbl.modulate = Color(0.38, 1.0, 0.56)

	if changed:
		_header_label.text = "TUTORIAL (%d / %d)" % [done_count, _steps.size()]
		if done_count >= _steps.size():
			_completed_all = true
			_header_label.text = "TUTORIAL COMPLETE! +2 PTS"
			_header_label.modulate = Color(1.0, 0.86, 0.24)
			GameSettings.record_stat("tutorial_done", 1.0, true)
			GameSettings.add_xp(150, 2)
