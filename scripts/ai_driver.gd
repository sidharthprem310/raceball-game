class_name AIDriver
extends RefCounted
## Lightweight Rocket-League-style AI brain for the Orange opponent car.
## Attacks toward Blue's goal (+Z), defends when the ball is behind it,
## uses boost strategically, and flips/jumps into close aerials.

var difficulty: int = 1 # 0=Easy, 1=Normal, 2=Pro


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

	var lead_time: float = lerpf(0.18, 0.45, float(difficulty) * 0.5)
	var predicted_ball: Vector3 = ball.global_position + ball.linear_velocity * lead_time
	predicted_ball.x = clampf(predicted_ball.x, -29.0, 29.0)
	predicted_ball.z = clampf(predicted_ball.z, -45.0, 45.0)

	# Aim slightly behind the ball relative to Blue's goal (+Z)
	var goal_pos := Vector3(0.0, 0.0, attack_goal_z)
	var ball_to_goal: Vector3 = (goal_pos - predicted_ball)
	ball_to_goal.y = 0.0
	if ball_to_goal.length_squared() < 0.01:
		ball_to_goal = Vector3(0.0, 0.0, 1.0)
	else:
		ball_to_goal = ball_to_goal.normalized()

	var car_pos: Vector3 = car.global_position
	var approach_offset: float = 3.6 if difficulty == 0 else (2.4 if difficulty == 1 else 1.8)
	var target: Vector3 = predicted_ball - ball_to_goal * approach_offset

	# If we're on the wrong side of the ball (ahead of it relative to goal), swing wide to get behind
	var car_to_ball: Vector3 = ball.global_position - car_pos
	var dist_to_ball: float = car_to_ball.length()
	if (car_pos.z - ball.global_position.z) * signf(attack_goal_z) > 2.5:
		var side_sign: float = -1.0 if car_pos.x >= ball.global_position.x else 1.0
		target = ball.global_position + Vector3(side_sign * 7.5, 0.0, -signf(attack_goal_z) * 8.0)

	# Close to ball and aligned -> drive straight through the center!
	if dist_to_ball < 6.5 and (ball.global_position.z - car_pos.z) * signf(attack_goal_z) > 0.2:
		target = predicted_ball

	var to_target: Vector3 = target - car_pos
	to_target.y = 0.0
	if to_target.length_squared() < 0.05:
		return out
	to_target = to_target.normalized()

	var fwd: Vector3 = -car.global_transform.basis.z
	var flat_fwd := Vector3(fwd.x, 0.0, fwd.z)
	if flat_fwd.length_squared() < 0.001:
		flat_fwd = Vector3(0.0, 0.0, 1.0)
	else:
		flat_fwd = flat_fwd.normalized()

	var right: Vector3 = car.global_transform.basis.x
	var flat_right := Vector3(right.x, 0.0, right.z)
	if flat_right.length_squared() < 0.001:
		flat_right = Vector3(1.0, 0.0, 0.0)
	else:
		flat_right = flat_right.normalized()

	var forward_dot: float = flat_fwd.dot(to_target)
	var right_dot: float = flat_right.dot(to_target)
	var skill_scale: float = 0.72 if difficulty == 0 else (0.90 if difficulty == 1 else 1.0)

	if forward_dot < -0.35 and dist_to_ball < 14.0:
		out["reverse"] = 0.85 * skill_scale
		out["steer"] = clampf(-right_dot * 2.5, -1.0, 1.0)
	else:
		out["throttle"] = skill_scale
		out["steer"] = clampf(right_dot * 2.6, -1.0, 1.0)
		out["handbrake"] = absf(right_dot) > 0.78 and car.linear_velocity.length() > 9.0

	# Boost when lined up and chasing/attacking
	if forward_dot > 0.82 and dist_to_ball > 9.0 and car.boost_meter > 12.0:
		out["boost"] = difficulty >= 1 or dist_to_ball > 22.0

	# Jump/strike when close to a slightly elevated ball
	if car.is_grounded and forward_dot > 0.75 and dist_to_ball < 6.2 and ball.global_position.y > 2.3 and ball.global_position.y < 6.5:
		out["jump"] = true

	# Self-right if flipped on roof
	if car.global_transform.basis.y.y < 0.25 and car.linear_velocity.length() < 6.0:
		out["jump"] = true

	return out
