class_name TouchControlsOverlay
extends Control
## Manages the mobile touch overlay:
## - Honors GameSettings touch_mode (0=Auto, 1=Always On, 2=Always Off)
## - Automatically hides whenever a physical gamepad is connected in Auto mode
## - Wires digital action buttons directly into Input.action_press/release

@export var force_show_on_desktop_without_gamepad: bool = false

var _manual_override: int = -1 # -1 = auto, 0 = force hide, 1 = force show
var _held_buttons: Dictionary = {}

@onready var joystick: RaceBallJoystick = $VirtualJoystick
@onready var jump_button: Button = $ActionPad/JumpButton
@onready var boost_button: Button = $ActionPad/BoostButton
@onready var handbrake_button: Button = $ActionPad/HandbrakeButton
@onready var cam_button: Button = $ActionPad/CamButton


func _ready() -> void:
	Input.joy_connection_changed.connect(_on_joy_connection_changed)
	GameSettings.settings_changed.connect(_refresh_visibility)
	_wire_action_button(jump_button, "jump")
	_wire_action_button(boost_button, "boost")
	_wire_action_button(handbrake_button, "handbrake")
	_wire_action_button(cam_button, "ball_cam_toggle")
	# Add compact FPP/TPP VIEW toggle button next to action buttons on mobile
	var action_pad := get_node_or_null("ActionPad") as Control
	if action_pad != null and action_pad.get_node_or_null("ViewButton") == null:
		var vbtn := Button.new()
		vbtn.name = "ViewButton"
		vbtn.text = "FPP/TPP"
		vbtn.position = Vector2(12.0, -52.0)
		vbtn.size = Vector2(96.0, 44.0)
		action_pad.add_child(vbtn)
		_wire_action_button(vbtn, "camera_view_toggle")
	_refresh_visibility()


func _exit_tree() -> void:
	_release_all_buttons()


func toggle_manual_override() -> void:
	_manual_override = 0 if visible else 1
	_refresh_visibility()


func _on_joy_connection_changed(_device: int, _connected: bool) -> void:
	if Input.get_connected_joypads().size() > 0:
		_manual_override = -1
	_refresh_visibility()


func _refresh_visibility() -> void:
	var has_gamepad: bool = Input.get_connected_joypads().size() > 0
	var setting_mode: int = int(GameSettings.controls.get("touch_mode", 0)) # 0=Auto, 1=On, 2=Off

	if setting_mode == 2:
		visible = false
	elif setting_mode == 1:
		visible = true
	elif has_gamepad:
		visible = false
	elif _manual_override == 1:
		visible = true
	elif _manual_override == 0:
		visible = false
	else:
		var is_mobile: bool = OS.has_feature("android") or OS.has_feature("ios") or OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()
		visible = is_mobile or force_show_on_desktop_without_gamepad

	if not visible:
		_release_all_buttons()
		if joystick != null:
			joystick.release_all()


func _wire_action_button(btn: Button, action_name: String) -> void:
	if btn == null:
		return
	btn.focus_mode = Control.FOCUS_NONE
	btn.button_down.connect(func() -> void:
		Input.action_press(action_name)
		_held_buttons[action_name] = true
		btn.modulate = Color(1.15, 1.15, 1.15, 1.0)
	)
	btn.button_up.connect(func() -> void:
		Input.action_release(action_name)
		_held_buttons[action_name] = false
		btn.modulate = Color(1.0, 1.0, 1.0, 1.0)
	)


func _release_all_buttons() -> void:
	for action_name: String in _held_buttons.keys():
		if _held_buttons[action_name]:
			Input.action_release(action_name)
			_held_buttons[action_name] = false
