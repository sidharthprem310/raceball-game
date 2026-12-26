class_name CameraController
extends Node3D
## Dynamic Follow Cam, Ball Cam, and FPP/TPP perspective controller with manual camera
## angle adjustments via Mouse (RMB drag), Gamepad Right Stick, Keyboard (I/J/K/L),
## and Touch screen drag.

signal view_mode_changed(is_fpp: bool)

@export var car_path: NodePath
@export var ball_path: NodePath
@export var follow_distance: float = 10.2
@export var follow_height: float = 4.2
@export var look_ahead_factor: float = 0.16
@export var position_smooth: float = 9.5
@export var rotation_smooth: float = 10.5
@export var boost_fov_bonus: float = 12.0
@export var max_ball_cam_tilt_deg: float = 34.0
@export var fpp_local_offset: Vector3 = Vector3(0.0, 0.92, -0.58)
@export var manual_auto_recenter_delay: float = 2.0

var is_fpp: bool = false
var manual_yaw: float = 0.0   # radians
var manual_pitch: float = 0.0 # radians

var _car: ArcadeCar
var _ball: RigidBody3D
var _camera: Camera3D
var _initialized: bool = false
var _shake_amount: float = 0.0
var _recenter_timer: float = 0.0
var _rmb_dragging: bool = false
var _look_touch_index: int = -1
var _bound_half_w: float = 30.5
var _bound_half_l: float = 46.5
var _bound_max_y: float = 14.8


func set_arena_bounds(half_w: float, half_l: float, max_y: float) -> void:
	_bound_half_w = maxf(half_w - 1.5, 16.0)
	_bound_half_l = maxf(half_l - 1.5, 24.0)
	_bound_max_y = maxf(max_y - 1.2, 10.0)


func _ready() -> void:
	top_level = true
	_camera = get_node_or_null("Camera3D") as Camera3D
	_car = get_node_or_null(car_path) as ArcadeCar
	if _car == null and get_parent() is ArcadeCar:
		_car = get_parent() as ArcadeCar
	_ball = get_node_or_null(ball_path) as RigidBody3D
	if _camera != null:
		_camera.fov = float(GameSettings.display.get("fov", 74.0))
		_camera.current = true
	view_mode_changed.emit(is_fpp)


func snap_to_target() -> void:
	_initialized = false
	_shake_amount = 0.0
	manual_yaw = 0.0
	manual_pitch = 0.0
	_recenter_timer = 0.0


func set_target_car(target_car: ArcadeCar) -> void:
	_car = target_car
	snap_to_target()


func toggle_fpp_tpp() -> void:
	is_fpp = not is_fpp
	manual_yaw = 0.0
	manual_pitch = 0.0
	_recenter_timer = 0.0
	_initialized = false
	view_mode_changed.emit(is_fpp)


func recenter_camera() -> void:
	manual_yaw = 0.0
	manual_pitch = 0.0
	_recenter_timer = 0.0


func add_manual_look(delta_yaw: float, delta_pitch: float) -> void:
	var sens: float = clampf(float(GameSettings.controls.get("camera_sensitivity", 1.0)), 0.5, 2.0)
	manual_yaw += delta_yaw * sens
	manual_pitch += delta_pitch * sens
	if is_fpp:
		manual_yaw = clampf(manual_yaw, -deg_to_rad(78.0), deg_to_rad(78.0))
		manual_pitch = clampf(manual_pitch, -deg_to_rad(22.0), deg_to_rad(42.0))
	else:
		manual_yaw = wrapf(manual_yaw, -PI, PI)
		manual_pitch = clampf(manual_pitch, -deg_to_rad(28.0), deg_to_rad(48.0))
	_recenter_timer = manual_auto_recenter_delay


func add_shake(strength: float) -> void:
	if not bool(GameSettings.display.get("camera_shake", true)):
		return
	_shake_amount = minf(_shake_amount + strength, 1.0)


func _unhandled_input(event: InputEvent) -> void:
	if get_tree().paused:
		return

	if event.is_action_pressed("camera_view_toggle"):
		toggle_fpp_tpp()
		return
	if event.is_action_pressed("camera_recenter"):
		recenter_camera()
		return

	# 1. Mouse manual look (Right Mouse Button drag; Middle click recenters)
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT:
			_rmb_dragging = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_MIDDLE and mb.pressed:
			recenter_camera()
	elif event is InputEventMouseMotion and _rmb_dragging:
		var mm := event as InputEventMouseMotion
		add_manual_look(-mm.relative.x * 0.0055, -mm.relative.y * 0.0045)

	# 2. Touch manual look (single free finger dragging outside HUD joystick/buttons)
	elif event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and _look_touch_index == -1:
			_look_touch_index = touch.index
		elif not touch.pressed and touch.index == _look_touch_index:
			_look_touch_index = -1
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _look_touch_index:
			add_manual_look(-drag.relative.x * 0.0065, -drag.relative.y * 0.0052)


func _physics_process(delta: float) -> void:
	if _car == null or _camera == null:
		return

	# 3. Keyboard (I/J/K/L) & 4. Gamepad Right Stick manual camera look
	var look_x: float = Input.get_action_strength("cam_look_right") - Input.get_action_strength("cam_look_left")
	var look_y: float = Input.get_action_strength("cam_look_up") - Input.get_action_strength("cam_look_down")
	if absf(look_x) > 0.02 or absf(look_y) > 0.02:
		add_manual_look(-look_x * 2.15 * delta, look_y * 1.65 * delta)
	else:
		if _recenter_timer > 0.0:
			_recenter_timer -= delta
		elif not _rmb_dragging and _look_touch_index == -1:
			# Gently re-align behind the car/ball after idle manual look
			manual_yaw = lerpf(manual_yaw, 0.0, clampf(delta * 2.4, 0.0, 1.0))
			manual_pitch = lerpf(manual_pitch, 0.0, clampf(delta * 2.4, 0.0, 1.0))

	if is_fpp:
		_update_fpp(delta)
	else:
		_update_tpp(delta)

	var base_fov: float = clampf(float(GameSettings.display.get("fov", 74.0)), 60.0, 100.0)
	var speed_t: float = clampf((_car.linear_velocity.length() - 12.0) / 30.0, 0.0, 1.0)
	var fpp_fov_boost: float = 4.0 if is_fpp else 0.0
	var target_fov: float = base_fov + fpp_fov_boost + boost_fov_bonus * speed_t * (1.0 if _car.is_boosting else 0.52)
	_camera.fov = lerpf(_camera.fov, target_fov, clampf(delta * 6.0, 0.0, 1.0))


func _update_fpp(delta: float) -> void:
	# Hood/cockpit first-person camera attached cleanly to car transform with manual look offset
	var cam_pos: Vector3 = _car.to_global(fpp_local_offset)
	var look_basis: Basis = _car.global_transform.basis * Basis(Vector3.UP, manual_yaw) * Basis(Vector3.RIGHT, manual_pitch)
	var shake_offset: Vector3 = _consume_shake(delta)
	global_position = cam_pos
	_camera.global_transform = Transform3D(look_basis.orthonormalized(), cam_pos + shake_offset)


func _update_tpp(delta: float) -> void:
	var car_pos: Vector3 = _car.global_position
	var car_fwd: Vector3 = -_car.global_transform.basis.z
	var flat_fwd := Vector3(car_fwd.x, 0.0, car_fwd.z)
	if flat_fwd.length_squared() < 0.001:
		flat_fwd = Vector3.FORWARD
	else:
		flat_fwd = flat_fwd.normalized()

	var use_ball_cam: bool = _car.ball_cam_active and _ball != null
	var has_manual_orbit: bool = absf(manual_yaw) > 0.02 or absf(manual_pitch) > 0.02
	var desired_pos: Vector3
	var desired_look: Vector3

	if use_ball_cam and not has_manual_orbit:
		var to_ball: Vector3 = _ball.global_position - car_pos
		var flat_to_ball := Vector3(to_ball.x, 0.0, to_ball.z)
		if flat_to_ball.length_squared() < 2.25:
			flat_to_ball = flat_fwd
		else:
			flat_to_ball = flat_to_ball.normalized()

		desired_pos = car_pos - flat_to_ball * follow_distance + Vector3.UP * follow_height
		var target_look: Vector3 = (_ball.global_position - desired_pos).normalized()
		var max_pitch_rad: float = deg_to_rad(max_ball_cam_tilt_deg)
		var horiz_len: float = Vector2(target_look.x, target_look.z).length()
		var pitch: float = clampf(atan2(target_look.y, maxf(horiz_len, 0.001)), -deg_to_rad(20.0), max_pitch_rad)
		var flat_dir := Vector3(target_look.x, 0.0, target_look.z)
		flat_dir = flat_to_ball if flat_dir.length_squared() < 0.0001 else flat_dir.normalized()
		var clamped_dir: Vector3 = (flat_dir * cos(pitch) + Vector3.UP * sin(pitch)).normalized()
		desired_look = desired_pos + clamped_dir * 20.0
	else:
		# Car Cam OR manual orbit around the car (works with Mouse / Right Stick / Keyboard / Touch!)
		var orbit_dir: Vector3 = (-flat_fwd).rotated(Vector3.UP, manual_yaw)
		var elev_h: float = follow_height + sin(manual_pitch) * 5.2
		var dist_adj: float = clampf(follow_distance * cos(manual_pitch * 0.55), 5.5, 13.5)
		desired_pos = car_pos + orbit_dir * dist_adj + Vector3.UP * elev_h
		var vel_ahead: Vector3 = _car.linear_velocity * (0.0 if has_manual_orbit else look_ahead_factor)
		vel_ahead.y = 0.0
		desired_look = car_pos + Vector3.UP * 1.25 + (-orbit_dir * (3.5 if has_manual_orbit else 8.0)) + vel_ahead

	desired_pos.x = clampf(desired_pos.x, -_bound_half_w, _bound_half_w)
	desired_pos.z = clampf(desired_pos.z, -_bound_half_l, _bound_half_l)
	desired_pos.y = clampf(desired_pos.y, 1.8, _bound_max_y)

	var cam_sens: float = clampf(float(GameSettings.controls.get("camera_sensitivity", 1.0)), 0.5, 2.0)
	if not _initialized:
		global_position = desired_pos
		var init_dir: Vector3 = (desired_look - global_position).normalized()
		if init_dir.length_squared() > 0.001:
			_camera.global_transform = Transform3D(Basis.looking_at(init_dir, Vector3.UP), global_position)
		_initialized = true
	else:
		global_position = global_position.lerp(desired_pos, clampf(position_smooth * cam_sens * delta, 0.0, 1.0))
		var target_dir: Vector3 = (desired_look - _camera.global_position).normalized()
		if target_dir.length_squared() > 0.001:
			var target_basis: Basis = Basis.looking_at(target_dir, Vector3.UP)
			var cur_q: Quaternion = _camera.global_transform.basis.get_rotation_quaternion()
			var tgt_q: Quaternion = target_basis.get_rotation_quaternion()
			var new_q: Quaternion = cur_q.slerp(tgt_q, clampf(rotation_smooth * cam_sens * delta, 0.0, 1.0))
			_camera.global_transform = Transform3D(Basis(new_q), global_position + _consume_shake(delta))


func _consume_shake(delta: float) -> Vector3:
	if _shake_amount <= 0.005:
		return Vector3.ZERO
	var off := Vector3(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0), 0.0) * _shake_amount * 0.45
	_shake_amount = maxf(_shake_amount - delta * 3.8, 0.0)
	return off
