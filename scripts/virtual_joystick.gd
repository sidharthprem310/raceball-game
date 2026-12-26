class_name RaceBallJoystick
extends Control
## Multi-touch virtual thumbstick (with mouse fallback for desktop testing).
## Feeds directly into Godot's unified Input Map using Input.action_press/release.

@export var max_radius: float = 72.0
@export var deadzone: float = 0.14
@export var knob_radius: float = 30.0
@export var base_color: Color = Color(0.08, 0.14, 0.24, 0.48)
@export var ring_color: Color = Color(0.45, 0.78, 1.0, 0.65)
@export var knob_color: Color = Color(0.9, 0.96, 1.0, 0.85)

var _touch_index: int = -1
var _mouse_active: bool = false
var _offset: Vector2 = Vector2.ZERO
var _active_actions: Dictionary = {
	"steer_left": false,
	"steer_right": false,
	"throttle": false,
	"reverse": false,
}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visibility_changed.connect(_on_visibility_changed)
	queue_redraw()


func _exit_tree() -> void:
	release_all()


func _on_visibility_changed() -> void:
	if not is_visible_in_tree():
		release_all()


func release_all() -> void:
	_touch_index = -1
	_mouse_active = false
	_offset = Vector2.ZERO
	for action_name: String in _active_actions.keys():
		if _active_actions[action_name]:
			Input.action_release(action_name)
			_active_actions[action_name] = false
	queue_redraw()


func _draw() -> void:
	var center := size * 0.5
	draw_circle(center, max_radius, base_color)
	draw_arc(center, max_radius, 0.0, TAU, 48, ring_color, 3.0, true)
	draw_arc(center, max_radius * 0.42, 0.0, TAU, 32, Color(1.0, 1.0, 1.0, 0.18), 1.5, true)
	draw_circle(center + _offset, knob_radius, knob_color)
	draw_arc(center + _offset, knob_radius, 0.0, TAU, 32, ring_color, 2.5, true)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and _touch_index == -1:
			_touch_index = touch.index
			_update_from_local_pos(touch.position)
			accept_event()
		elif not touch.pressed and touch.index == _touch_index:
			release_all()
			accept_event()
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _touch_index:
			_update_from_local_pos(drag.position)
			accept_event()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_mouse_active = true
				_update_from_local_pos(mb.position)
				accept_event()
			elif _mouse_active:
				release_all()
				accept_event()
	elif event is InputEventMouseMotion and _mouse_active:
		var mm := event as InputEventMouseMotion
		_update_from_local_pos(mm.position)
		accept_event()


func _update_from_local_pos(local_pos: Vector2) -> void:
	var center := size * 0.5
	var raw := local_pos - center
	if raw.length() > max_radius:
		raw = raw.normalized() * max_radius
	_offset = raw

	var norm := raw / max_radius
	_set_action_strength("steer_right", maxf(norm.x, 0.0))
	_set_action_strength("steer_left", maxf(-norm.x, 0.0))
	_set_action_strength("throttle", maxf(-norm.y, 0.0))
	_set_action_strength("reverse", maxf(norm.y, 0.0))
	queue_redraw()


func _set_action_strength(action_name: String, strength: float) -> void:
	if strength > deadzone:
		var mapped := clampf((strength - deadzone) / (1.0 - deadzone), 0.0, 1.0)
		Input.action_press(action_name, mapped)
		_active_actions[action_name] = true
	elif _active_actions.get(action_name, false):
		Input.action_release(action_name)
		_active_actions[action_name] = false
