class_name AIDriver
extends RefCounted
## Role-aware tactical AI brain for multi-car football matches (1v1, 2v2, 3v3, 5v5, 7v7).
## Supports three distinct football roles:
## - "defend" (Goalkeeper / Defender): protects own goal box & clears threats
## - "pass"   (Midfielder): holds midfield lane, intercepts, and feeds angled passes forward
## - "shoot"  (Striker): presses high and finishes shots toward the opponent's goal

var difficulty: int = 1 # 0=Easy, 1=Normal, 2=Pro
var role: String = "shoot" # "defend", "pass", "shoot"
var lane_offset_x: float = 0.0 # Horizontal spread for larger teams (5v5, 7v7)


func compute_inputs(car: ArcadeCar, ball: RigidBody3D, attack_goal_z: float) -> Dictionary:
	var out: Dictionary = {
		"throttle": 0.0,
		"reverse": 0.0,
		"steer": 0.0,
		"pitch": 0.0,
		"handbrake": false,
		"boost": false,
		"jump": false,
	}
	if car == null or ball == null:
		return out

	var lead_time: float = lerpf(0.18, 0.44, float(difficulty) * 0.5)
	var predicted_ball: Vector3 = ball.global_position + ball.linear_velocity * lead_time
	var field_sign: float = signf(attack_goal_z) # +1 if attacking +Z, -1 if attacking -Z
	var defend_goal_z: float = -attack_goal_z
	var car_pos: Vector3 = car.global_position
	var ball_dist: float = car_pos.distance_to(ball.global_position)

	# Decide tactical target based on assigned football role
	var target: Vector3 = predicted_ball
	match role:
		"defend":
			var ball_in_danger: bool = (ball.global_position.z * field_sign) < -8.0 or ball_dist < 18.0
			if ball_in_danger:
				# Clear ball away from own goal!
				target = predicted_ball + Vector3(0.0, 0.0, -field_sign * 2.2)
			else:
				# Hold goal-line / back-line guard position mirrored to ball X
				var guard_z: float = defend_goal_z * 0.72
				var guard_x: float = clampf(ball.global_position.x * 0.45 + lane_offset_x * 0.5, -14.0, 14.0)
				target = Vector3(guard_x, 0.0, guard_z)
		"pass":
			# Midfielder: press ball in mid-zone or hold lane to pass forward diagonally toward goal
			var in_mid_zone: bool = absf(ball.global_position.z) < absf(attack_goal_z) * 0.68 or ball_dist < 22.0
			if in_mid_zone:
				var aim_dir: Vector3 = (Vector3(lane_offset_x * 0.6, 0.0, attack_goal_z) - predicted_ball).normalized()
				target = predicted_ball - aim_dir * 2.8
			else:
				target = Vector3(lane_offset_x, 0.0, predicted_ball.z * 0.35)
		_:
			# Striker / Shoot: align behind ball directly toward opponent goal mouth
			var goal_pos := Vector3(0.0, 0.0, attack_goal_z)
			var ball_to_goal: Vector3 = goal_pos - predicted_ball
			ball_to_goal.y = 0.0
			ball_to_goal = Vector3(0.0, 0.0, field_sign) if ball_to_goal.length_squared() < 0.01 else ball_to_goal.normalized()
			var approach: float = 3.2 if difficulty == 0 else (2.2 if difficulty == 1 else 1.7)
			target = predicted_ball - ball_to_goal * approach
			if (car_pos.z - ball.global_position.z) * field_sign > 2.5:
				var swing: float = -1.0 if car_pos.x >= ball.global_position.x else 1.0
				target = ball.global_position + Vector3(swing * 7.5, 0.0, -field_sign * 8.0)
			if ball_dist < 6.8 and (ball.global_position.z - car_pos.z) * field_sign > 0.2:
				target = predicted_ball

	var to_target: Vector3 = target - car_pos
	to_target.y = 0.0
	if to_target.length_squared() < 1.2:
		return out
	to_target = to_target.normalized()

	var fwd: Vector3 = -car.global_transform.basis.z
	var flat_fwd := Vector3(fwd.x, 0.0, fwd.z)
	flat_fwd = Vector3(0.0, 0.0, field_sign) if flat_fwd.length_squared() < 0.001 else flat_fwd.normalized()
	var right: Vector3 = car.global_transform.basis.x
	var flat_right := Vector3(right.x, 0.0, right.z)
	flat_right = Vector3(1.0, 0.0, 0.0) if flat_right.length_squared() < 0.001 else flat_right.normalized()

	var forward_dot: float = flat_fwd.dot(to_target)
	var right_dot: float = flat_right.dot(to_target)
	var skill_scale: float = 0.72 if difficulty == 0 else (0.90 if difficulty == 1 else 1.0)

	if forward_dot < -0.35 and ball_dist < 14.0:
		out["reverse"] = 0.85 * skill_scale
		out["steer"] = clampf(-right_dot * 2.5, -1.0, 1.0)
	else:
		out["throttle"] = skill_scale
		out["steer"] = clampf(right_dot * 2.6, -1.0, 1.0)
		out["handbrake"] = absf(right_dot) > 0.78 and car.linear_velocity.length() > 9.0

	if forward_dot > 0.82 and ball_dist > 9.0 and car.boost_meter > 12.0:
		out["boost"] = (role == "shoot" or ball_dist > 20.0) and (difficulty >= 1 or ball_dist > 24.0)

	if car.is_grounded and forward_dot > 0.75 and ball_dist < 6.4 and ball.global_position.y > 2.2 and ball.global_position.y < 6.8:
		out["jump"] = true

	if car.global_transform.basis.y.y < 0.25 and car.linear_velocity.length() < 6.0:
		out["jump"] = true

	return out
