extends Node
## Firebase Auth + Cloud Firestore REST Client (PC Windows + Android, zero native SDK bloat).
## Autoloaded as `FirebaseAuth`.
##
## Features:
## - Email/Password Sign-Up, Sign-In, Password Reset, Token Auto-Refresh & Persistent Session
## - Strict per-user identity: personal name/profile NEVER shown unless signed in!
## - Cloud sync for `players/{uid}` (private stats, achievements, upgrades, ban status)
## - Privacy-safe `public_profiles/{uid}` (ONLY code, name, level, xp)
## - Ban & Appeal workflow (`ban_appeals/{appealId}`) — players can request unban
## - Admin Panel API (gated strictly by Firestore `admins/{uid}` + server-side Security Rules)

signal auth_state_changed(signed_in: bool)
signal auth_succeeded(user_info: Dictionary)
signal auth_failed(error_message: String)
signal profile_synced(profile_data: Dictionary)
signal ban_status_changed(is_banned: bool, reason: String)
signal admin_status_changed(is_admin: bool)
signal appeal_submitted(success: bool, message: String)
signal appeals_loaded(appeals: Array[Dictionary])
signal admin_players_loaded(players: Array[Dictionary])
signal admin_appeals_loaded(appeals: Array[Dictionary])
signal admin_action_finished(success: bool, message: String)
signal leaderboard_loaded(entries: Array[Dictionary])
signal cloud_rooms_loaded(rooms: Array[Dictionary])
signal verification_sent(success: bool, message: String)
signal email_verified_changed(verified: bool)
signal status_message(message: String)

const CONFIG_RES_PATH := "res://firebase_config.json"
const SESSION_SAVE_PATH := "user://raceball_auth_session.cfg"
const NAME_HINTS_PATH := "user://raceball_login_hints.cfg"

var is_configured: bool = false
var project_id: String = ""
var api_key: String = ""
var auth_domain: String = ""

var is_signed_in: bool = false
var is_guest_mode: bool = false
var is_admin: bool = false
var is_banned: bool = false
var email_verified: bool = false
var ban_reason: String = ""
var uid: String = ""
var email: String = ""
var display_name: String = ""
var id_token: String = ""
var refresh_token: String = ""
var token_expires_at: float = 0.0

var _login_name_hints: Dictionary = {} # lower(display_name) -> email (stored strictly locally on device)

var _sync_debounce: float = 0.0
var _pending_sync: bool = false
var _refresh_in_flight: bool = false
var _active_reqs: Array[HTTPRequest] = []


func _ready() -> void:
	_load_firebase_config()
	_load_login_hints()
	if is_configured:
		_load_saved_session()
		if not refresh_token.is_empty():
			_refresh_id_token(true)


func _process(delta: float) -> void:
	if _pending_sync:
		_sync_debounce -= delta
		if _sync_debounce <= 0.0:
			_pending_sync = false
			push_player_profile()

	if is_signed_in and not refresh_token.is_empty() and not _refresh_in_flight:
		var now: float = Time.get_unix_time_from_system()
		if now > token_expires_at - 120.0:
			_refresh_id_token(false)


func _load_firebase_config() -> void:
	is_configured = false
	if not FileAccess.file_exists(CONFIG_RES_PATH):
		return
	var f := FileAccess.open(CONFIG_RES_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if not (parsed is Dictionary):
		return
	var d: Dictionary = parsed
	project_id = str(d.get("project_id", "")).strip_edges()
	api_key = str(d.get("api_key", "")).strip_edges()
	auth_domain = str(d.get("auth_domain", "")).strip_edges()
	is_configured = (not project_id.is_empty()) and (not api_key.is_empty())


func get_setup_hint() -> String:
	return "Cloud account service is not linked yet. Please contact the developer or check connection settings."


func get_auth_label() -> String:
	if is_signed_in:
		var tag: String = " [ADMIN]" if is_admin else ""
		var nm: String = display_name if not display_name.is_empty() else "Player"
		return nm + tag
	if is_guest_mode:
		return "Guest (Offline)"
	return "Sign In Required"


func can_play_single_player() -> bool:
	if is_signed_in and is_banned:
		return false
	return is_signed_in or is_guest_mode


func can_play_multiplayer() -> bool:
	if is_signed_in and is_banned:
		return false
	# When Firebase is configured, online multiplayer requires an authorized account!
	if is_configured:
		return is_signed_in
	return is_signed_in or is_guest_mode


# --- Guest / Sign Out ---
func enter_guest_mode() -> void:
	_clear_session_vars()
	is_guest_mode = true
	auth_state_changed.emit(false)
	status_message.emit("Playing as Guest (local offline only).")


func sign_out() -> void:
	_clear_session_vars()
	is_guest_mode = false
	if FileAccess.file_exists(SESSION_SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SESSION_SAVE_PATH))
	GameSettings.reset_live_to_guest()
	admin_status_changed.emit(false)
	ban_status_changed.emit(false, "")
	auth_state_changed.emit(false)
	status_message.emit("Signed out.")


func _clear_session_vars() -> void:
	is_signed_in = false
	is_admin = false
	is_banned = false
	email_verified = false
	ban_reason = ""
	uid = ""
	email = ""
	display_name = ""
	id_token = ""
	refresh_token = ""
	token_expires_at = 0.0
	_pending_sync = false


func _save_login_hint(dname: String, mail: String) -> void:
	var k: String = dname.strip_edges().to_lower()
	if k.is_empty() or not mail.contains("@"):
		return
	_login_name_hints[k] = mail.strip_edges()
	var cfg := ConfigFile.new()
	for hk: String in _login_name_hints.keys():
		cfg.set_value("hints", hk, str(_login_name_hints[hk]))
	cfg.save(NAME_HINTS_PATH)


func _load_login_hints() -> void:
	_login_name_hints.clear()
	var cfg := ConfigFile.new()
	if cfg.load(NAME_HINTS_PATH) != OK:
		return
	if cfg.has_section("hints"):
		for k: String in cfg.get_section_keys("hints"):
			_login_name_hints[k.to_lower()] = str(cfg.get_value("hints", k, ""))


# --- Email/Password Auth ---
func sign_up(user_email: String, password: String, user_display_name: String) -> void:
	if not is_configured:
		auth_failed.emit(get_setup_hint())
		return
	var clean_email: String = user_email.strip_edges()
	var clean_name: String = user_display_name.strip_edges().left(24)
	if clean_name.is_empty():
		auth_failed.emit("Please enter a player display name.")
		return
	if clean_email.is_empty() or not clean_email.contains("@"):
		auth_failed.emit("Please enter a valid email address.")
		return
	if password.length() < 6:
		auth_failed.emit("Password must be at least 6 characters.")
		return

	var url: String = "https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=%s" % api_key
	var body: String = JSON.stringify({
		"email": clean_email,
		"password": password,
		"returnSecureToken": true,
	})
	_do_request(url, HTTPClient.METHOD_POST, ["Content-Type: application/json"], body, func(ok: bool, code: int, data: Variant) -> void:
		if not ok or code != 200 or not (data is Dictionary):
			auth_failed.emit(_parse_firebase_error(data, "Account creation failed (HTTP %d)." % code))
			return
		_apply_auth_response(data as Dictionary, clean_name)
		_save_login_hint(clean_name, clean_email)
		_update_auth_display_name(clean_name)
		send_email_verification()
		_create_or_load_player_doc(clean_name)
	)


func sign_in(identifier: String, password: String) -> void:
	if not is_configured:
		auth_failed.emit(get_setup_hint())
		return
	var raw_id: String = identifier.strip_edges()
	if raw_id.is_empty() or password.is_empty():
		auth_failed.emit("Please enter your email/display name and password.")
		return
	var clean_email: String = raw_id
	if not raw_id.contains("@"):
		var lookup_key: String = raw_id.to_lower()
		if _login_name_hints.has(lookup_key):
			clean_email = str(_login_name_hints[lookup_key])
		else:
			auth_failed.emit("First sign-in on this device requires your registered email address.")
			return

	var url: String = "https://identitytoolkit.googleapis.com/v1/accounts:signInWithPassword?key=%s" % api_key
	var body: String = JSON.stringify({
		"email": clean_email,
		"password": password,
		"returnSecureToken": true,
	})
	_do_request(url, HTTPClient.METHOD_POST, ["Content-Type: application/json"], body, func(ok: bool, code: int, data: Variant) -> void:
		if not ok or code != 200 or not (data is Dictionary):
			auth_failed.emit(_parse_firebase_error(data, "Sign-in failed (HTTP %d)." % code))
			return
		_apply_auth_response(data as Dictionary, "")
		_save_login_hint(display_name, email)
		check_email_verified()
		_create_or_load_player_doc(display_name)
	)


func send_email_verification() -> void:
	if not is_configured or id_token.is_empty():
		verification_sent.emit(false, "Sign in first to verify your email.")
		return
	var url: String = "https://identitytoolkit.googleapis.com/v1/accounts:sendOobCode?key=%s" % api_key
	var body: String = JSON.stringify({
		"requestType": "VERIFY_EMAIL",
		"idToken": id_token,
	})
	_do_request(url, HTTPClient.METHOD_POST, ["Content-Type: application/json"], body, func(ok: bool, code: int, data: Variant) -> void:
		if ok and code == 200:
			var msg: String = "Verification email sent to %s! Open the link in your inbox (check Spam too)." % email
			verification_sent.emit(true, msg)
			status_message.emit(msg)
		else:
			var emsg: String = _parse_firebase_error(data, "Could not send verification email.")
			verification_sent.emit(false, emsg)
	)


func check_email_verified() -> void:
	if not is_configured or id_token.is_empty():
		return
	var url: String = "https://identitytoolkit.googleapis.com/v1/accounts:lookup?key=%s" % api_key
	var body: String = JSON.stringify({"idToken": id_token})
	_do_request(url, HTTPClient.METHOD_POST, ["Content-Type: application/json"], body, func(ok: bool, code: int, data: Variant) -> void:
		if ok and code == 200 and (data is Dictionary):
			var users_v: Variant = (data as Dictionary).get("users", [])
			if users_v is Array and (users_v as Array).size() > 0:
				var u: Dictionary = (users_v as Array)[0] as Dictionary
				email_verified = bool(u.get("emailVerified", false))
				email_verified_changed.emit(email_verified)
	)


func send_password_reset(user_email: String) -> void:
	if not is_configured:
		auth_failed.emit(get_setup_hint())
		return
	var clean_email: String = user_email.strip_edges()
	if clean_email.is_empty() or not clean_email.contains("@"):
		auth_failed.emit("Enter your registered email address first.")
		return
	var url: String = "https://identitytoolkit.googleapis.com/v1/accounts:sendOobCode?key=%s" % api_key
	var body: String = JSON.stringify({
		"requestType": "PASSWORD_RESET",
		"email": clean_email,
	})
	_do_request(url, HTTPClient.METHOD_POST, ["Content-Type: application/json"], body, func(ok: bool, code: int, data: Variant) -> void:
		if ok and code == 200:
			status_message.emit("Password reset link sent to %s! Verify your email to create a new password." % clean_email)
		else:
			auth_failed.emit(_parse_firebase_error(data, "Could not send reset email."))
	)


func _update_auth_display_name(new_name: String) -> void:
	if id_token.is_empty():
		return
	var url: String = "https://identitytoolkit.googleapis.com/v1/accounts:update?key=%s" % api_key
	var body: String = JSON.stringify({
		"idToken": id_token,
		"displayName": new_name,
		"returnSecureToken": false,
	})
	_do_request(url, HTTPClient.METHOD_POST, ["Content-Type: application/json"], body, func(_ok: bool, _c: int, _d: Variant) -> void: pass)


func _apply_auth_response(d: Dictionary, fallback_name: String) -> void:
	uid = str(d.get("localId", ""))
	email = str(d.get("email", ""))
	id_token = str(d.get("idToken", ""))
	refresh_token = str(d.get("refreshToken", ""))
	var expires_in: int = int(str(d.get("expiresIn", "3600")))
	token_expires_at = Time.get_unix_time_from_system() + float(expires_in)
	var dname: String = str(d.get("displayName", "")).strip_edges()
	if dname.is_empty():
		dname = fallback_name if not fallback_name.is_empty() else email.split("@")[0].left(20)
	display_name = dname
	is_signed_in = not uid.is_empty() and not id_token.is_empty()
	is_guest_mode = false
	_save_session()


func _refresh_id_token(silent_startup: bool) -> void:
	if refresh_token.is_empty() or not is_configured:
		return
	_refresh_in_flight = true
	var url: String = "https://securetoken.googleapis.com/v1/token?key=%s" % api_key
	var form: String = "grant_type=refresh_token&refresh_token=%s" % refresh_token.uri_encode()
	_do_request(url, HTTPClient.METHOD_POST, ["Content-Type: application/x-www-form-urlencoded"], form, func(ok: bool, code: int, data: Variant) -> void:
		_refresh_in_flight = false
		if not ok or code != 200 or not (data is Dictionary):
			if silent_startup:
				sign_out()
			return
		var d: Dictionary = data as Dictionary
		id_token = str(d.get("id_token", ""))
		refresh_token = str(d.get("refresh_token", refresh_token))
		uid = str(d.get("user_id", uid))
		var expires_in: int = int(str(d.get("expires_in", "3600")))
		token_expires_at = Time.get_unix_time_from_system() + float(expires_in)
		is_signed_in = not uid.is_empty() and not id_token.is_empty()
		_save_session()
		if silent_startup and is_signed_in:
			check_email_verified()
			_create_or_load_player_doc(display_name)
	)


func _save_session() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("auth", "uid", uid)
	cfg.set_value("auth", "email", email)
	cfg.set_value("auth", "display_name", display_name)
	cfg.set_value("auth", "refresh_token", refresh_token)
	cfg.save(SESSION_SAVE_PATH)


func _load_saved_session() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SESSION_SAVE_PATH) != OK:
		return
	uid = str(cfg.get_value("auth", "uid", ""))
	email = str(cfg.get_value("auth", "email", ""))
	display_name = str(cfg.get_value("auth", "display_name", ""))
	refresh_token = str(cfg.get_value("auth", "refresh_token", ""))


# --- Firestore Helpers ---
func _firestore_base() -> String:
	return "https://firestore.googleapis.com/v1/projects/%s/databases/(default)/documents" % project_id


func _auth_headers() -> Array[String]:
	return [
		"Content-Type: application/json",
		"Authorization: Bearer %s" % id_token,
	]


func _friend_code_for_uid(u: String) -> String:
	var hc := HashingContext.new()
	hc.start(HashingContext.HASH_SHA256)
	hc.update(("RB_CODE:" + u).to_utf8_buffer())
	var hx: String = hc.finish().hex_encode().to_upper()
	return "RB-%s-%s" % [hx.substr(0, 4), hx.substr(4, 2)]


func _create_or_load_player_doc(preferred_name: String) -> void:
	if not is_signed_in:
		return
	var url: String = "%s/players/%s" % [_firestore_base(), uid.uri_encode()]
	_do_request(url, HTTPClient.METHOD_GET, _auth_headers(), "", func(ok: bool, code: int, data: Variant) -> void:
		if ok and code == 200 and (data is Dictionary):
			var p: Dictionary = _from_firestore_doc(data as Dictionary)
			_apply_loaded_cloud_profile(p)
		elif code == 404:
			# First-time cloud profile creation
			var pname: String = preferred_name.strip_edges().left(24)
			if pname.is_empty():
				pname = email.split("@")[0].left(20)
			display_name = pname
			_create_initial_player_doc(pname)
		else:
			auth_failed.emit("Could not load player profile (HTTP %d: %s)." % [code, _parse_firestore_error(data, "permission denied")])
			return
		_check_admin_role()
	)


func _create_initial_player_doc(pname: String) -> void:
	var fcode: String = _friend_code_for_uid(uid)
	var clean_email: String = email.strip_edges().to_lower()
	var doc: Dictionary = {
		"uid": uid,
		"displayName": pname.strip_edges().left(24),
		"email": clean_email,
		"friendCode": fcode,
		"xp": 0,
		"level": 1,
		"upgradePoints": 8,
		"stats": GameSettings.DEFAULT_STATS.duplicate(true),
		"unlockedAchievements": {},
		"carConfig": _serialize_car_config(GameSettings.DEFAULT_CAR),
		"banned": false,
		"banReason": "",
		"bannedAt": "",
		"bannedBy": "",
		"updatedAt": int(Time.get_unix_time_from_system()),
	}
	var url: String = "%s/players?documentId=%s" % [_firestore_base(), uid.uri_encode()]
	var payload: String = JSON.stringify({"fields": _to_firestore_fields(doc)})
	_do_request(url, HTTPClient.METHOD_POST, _auth_headers(), payload, func(ok: bool, code: int, data: Variant) -> void:
		if ok and (code == 200 or code == 201):
			_apply_loaded_cloud_profile(doc)
			_push_public_profile(doc)
		elif code == 409:
			# Document already exists — reload it cleanly
			_create_or_load_player_doc(pname)
		else:
			auth_failed.emit("Could not create cloud profile (HTTP %d: %s)." % [code, _parse_firestore_error(data, "permission denied")])
	)


func _apply_loaded_cloud_profile(p: Dictionary) -> void:
	display_name = str(p.get("displayName", display_name)).strip_edges().left(24)
	is_banned = bool(p.get("banned", false))
	ban_reason = str(p.get("banReason", ""))
	_save_session()

	GameSettings.apply_cloud_profile(p)
	profile_synced.emit(p)
	ban_status_changed.emit(is_banned, ban_reason)
	auth_state_changed.emit(true)
	auth_succeeded.emit(p)


func queue_profile_sync() -> void:
	if not is_signed_in or is_banned or not is_configured:
		return
	_pending_sync = true
	_sync_debounce = 2.0


func push_player_profile() -> void:
	if not is_signed_in or is_banned or not is_configured:
		return
	var xp_v: int = maxi(0, GameSettings.total_xp)
	var lvl_v: int = GameSettings.get_level_from_xp(xp_v)
	var fcode: String = _friend_code_for_uid(uid)
	var updates: Dictionary = {
		"displayName": display_name,
		"friendCode": fcode,
		"xp": xp_v,
		"level": lvl_v,
		"upgradePoints": clampi(GameSettings.upgrade_points, 0, 5000),
		"stats": GameSettings.stats.duplicate(true),
		"unlockedAchievements": GameSettings.unlocked_achievements.duplicate(true),
		"carConfig": _serialize_car_config(GameSettings.car_config),
		"updatedAt": int(Time.get_unix_time_from_system()),
	}
	var mask: String = _build_update_mask(updates.keys())
	var url: String = "%s/players/%s?%s" % [_firestore_base(), uid.uri_encode(), mask]
	var payload: String = JSON.stringify({"fields": _to_firestore_fields(updates)})
	_do_request(url, HTTPClient.METHOD_PATCH, _auth_headers(), payload, func(_ok: bool, _c: int, _d: Variant) -> void: pass)
	_push_public_profile({
		"uid": uid,
		"friendCode": fcode,
		"displayName": display_name,
		"level": lvl_v,
		"xp": xp_v,
		"updatedAt": int(Time.get_unix_time_from_system()),
	})


func _push_public_profile(p: Dictionary) -> void:
	if not is_signed_in or not is_configured:
		return
	var pub_doc: Dictionary = {
		"uid": uid,
		"friendCode": str(p.get("friendCode", _friend_code_for_uid(uid))),
		"displayName": str(p.get("displayName", display_name)),
		"level": maxi(1, int(p.get("level", 1))),
		"xp": maxi(0, int(p.get("xp", 0))),
		"updatedAt": int(Time.get_unix_time_from_system()),
	}
	var url: String = "%s/public_profiles/%s" % [_firestore_base(), uid.uri_encode()]
	var payload: String = JSON.stringify({"fields": _to_firestore_fields(pub_doc)})
	_do_request(url, HTTPClient.METHOD_PATCH, _auth_headers(), payload, func(_ok: bool, _c: int, _d: Variant) -> void: pass)


func refresh_my_ban_status() -> void:
	if not is_signed_in or not is_configured:
		return
	_create_or_load_player_doc(display_name)


func _check_admin_role() -> void:
	if not is_signed_in or not is_configured:
		is_admin = false
		admin_status_changed.emit(false)
		return
	var url: String = "%s/admins/%s" % [_firestore_base(), uid.uri_encode()]
	_do_request(url, HTTPClient.METHOD_GET, _auth_headers(), "", func(ok: bool, code: int, _data: Variant) -> void:
		is_admin = (ok and code == 200)
		admin_status_changed.emit(is_admin)
	)


# --- Player Ban Appeal (Request Admin to Revoke Ban) ---
func submit_ban_appeal(appeal_message: String) -> void:
	if not is_signed_in or not is_configured:
		appeal_submitted.emit(false, "Sign in with your account first.")
		return
	var clean_msg: String = appeal_message.strip_edges().left(600)
	if clean_msg.length() < 5:
		appeal_submitted.emit(false, "Please write a short reason (at least 5 characters).")
		return
	var doc: Dictionary = {
		"uid": uid,
		"displayName": display_name,
		"friendCode": _friend_code_for_uid(uid),
		"banReason": ban_reason.left(300),
		"message": clean_msg,
		"status": "pending",
		"adminNote": "",
		"createdAt": int(Time.get_unix_time_from_system()),
		"reviewedAt": 0,
		"reviewedBy": "",
	}
	var url: String = "%s/ban_appeals" % _firestore_base()
	var payload: String = JSON.stringify({"fields": _to_firestore_fields(doc)})
	_do_request(url, HTTPClient.METHOD_POST, _auth_headers(), payload, func(ok: bool, code: int, data: Variant) -> void:
		if ok and (code == 200 or code == 201):
			appeal_submitted.emit(true, "Appeal submitted! Admin Sidharth Prem will review it soon.")
			load_my_appeals()
		else:
			appeal_submitted.emit(false, _parse_firestore_error(data, "Could not submit appeal (HTTP %d)." % code))
	)


func load_my_appeals() -> void:
	if not is_signed_in or not is_configured:
		return
	var q_body: String = JSON.stringify({
		"structuredQuery": {
			"from": [{"collectionId": "ban_appeals"}],
			"where": {
				"fieldFilter": {
					"field": {"fieldPath": "uid"},
					"op": "EQUAL",
					"value": {"stringValue": uid},
				}
			},
			"limit": 20,
		}
	})
	var url: String = "%s:runQuery" % _firestore_base()
	_do_request(url, HTTPClient.METHOD_POST, _auth_headers(), q_body, func(ok: bool, code: int, data: Variant) -> void:
		var out: Array[Dictionary] = []
		if ok and code == 200 and (data is Array):
			for row: Variant in data:
				if row is Dictionary and (row as Dictionary).has("document"):
					var doc_d: Dictionary = (row as Dictionary)["document"]
					var parsed: Dictionary = _from_firestore_doc(doc_d)
					parsed["_doc_id"] = str(doc_d.get("name", "")).get_file()
					out.append(parsed)
		appeals_loaded.emit(out)
	)


# --- Global Leaderboards (Reads ONLY public_profiles: name, level, xp, friendCode) ---
func fetch_leaderboard() -> void:
	if not is_signed_in or not is_configured:
		leaderboard_loaded.emit([])
		return
	var url: String = "%s/public_profiles?pageSize=100" % _firestore_base()
	_do_request(url, HTTPClient.METHOD_GET, _auth_headers(), "", func(ok: bool, code: int, data: Variant) -> void:
		var out: Array[Dictionary] = []
		if ok and code == 200 and (data is Dictionary):
			var docs: Variant = (data as Dictionary).get("documents", [])
			if docs is Array:
				for item: Variant in docs:
					if item is Dictionary:
						out.append(_from_firestore_doc(item as Dictionary))
			out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return int(a.get("xp", 0)) > int(b.get("xp", 0))
			)
		leaderboard_loaded.emit(out)
	)


# --- Cross-Internet Cloud Room Directory (Firestore `rooms/{roomId}`, NO PIN stored!) ---
func publish_cloud_room(room_id: String, info: Dictionary) -> void:
	if not is_signed_in or is_banned or not is_configured:
		return
	var safe_id: String = room_id.strip_edges().left(40)
	var doc: Dictionary = {
		"roomId": safe_id,
		"name": str(info.get("name", "RaceBall Room")).left(32),
		"hostUid": uid,
		"hostName": display_name.left(24),
		"region": str(info.get("region", "Asia")).left(32),
		"ip": str(info.get("ip", "")).left(48),
		"port": clampi(int(info.get("port", 7777)), 1024, 65535),
		"isPrivate": bool(info.get("private", false)),
		"teamSize": clampi(int(info.get("team_size", 1)), 1, 7),
		"players": clampi(int(info.get("players", 1)), 1, 14),
		"maxPlayers": clampi(int(info.get("max_players", 2)), 2, 14),
		"updatedAt": int(Time.get_unix_time_from_system()),
	}
	var url: String = "%s/rooms/%s" % [_firestore_base(), safe_id.uri_encode()]
	var payload: String = JSON.stringify({"fields": _to_firestore_fields(doc)})
	_do_request(url, HTTPClient.METHOD_PATCH, _auth_headers(), payload, func(_ok: bool, _c: int, _d: Variant) -> void: pass)


func fetch_cloud_rooms(region_filter: String = "All Regions") -> void:
	if not is_signed_in or not is_configured:
		cloud_rooms_loaded.emit([])
		return
	var url: String = "%s/rooms?pageSize=60" % _firestore_base()
	_do_request(url, HTTPClient.METHOD_GET, _auth_headers(), "", func(ok: bool, code: int, data: Variant) -> void:
		var out: Array[Dictionary] = []
		if ok and code == 200 and (data is Dictionary):
			var now_s: int = int(Time.get_unix_time_from_system())
			var docs: Variant = (data as Dictionary).get("documents", [])
			if docs is Array:
				for item: Variant in docs:
					if item is Dictionary:
						var d: Dictionary = _from_firestore_doc(item as Dictionary)
						var age: int = now_s - int(d.get("updatedAt", 0))
						if age > 3600:
							continue
						if region_filter != "All Regions" and str(d.get("region", "")) != region_filter:
							continue
						out.append(d)
		cloud_rooms_loaded.emit(out)
	)


func delete_cloud_room(room_id: String) -> void:
	if not is_signed_in or not is_configured or room_id.is_empty():
		return
	var url: String = "%s/rooms/%s" % [_firestore_base(), room_id.uri_encode()]
	_do_request(url, HTTPClient.METHOD_DELETE, _auth_headers(), "", func(_ok: bool, _c: int, _d: Variant) -> void: pass)


# --- Admin Panel API (Enforced by Firestore Rules: requires `admins/{uid}`) ---
func admin_fetch_players() -> void:
	if not is_admin or not is_configured:
		admin_action_finished.emit(false, "Admin access required.")
		return
	var url: String = "%s/players?pageSize=200" % _firestore_base()
	_do_request(url, HTTPClient.METHOD_GET, _auth_headers(), "", func(ok: bool, code: int, data: Variant) -> void:
		var out: Array[Dictionary] = []
		if ok and code == 200 and (data is Dictionary):
			var docs: Variant = (data as Dictionary).get("documents", [])
			if docs is Array:
				for item: Variant in docs:
					if item is Dictionary:
						var parsed: Dictionary = _from_firestore_doc(item as Dictionary)
						parsed["_doc_id"] = str((item as Dictionary).get("name", "")).get_file()
						out.append(parsed)
			admin_players_loaded.emit(out)
		else:
			admin_action_finished.emit(false, _parse_firestore_error(data, "Failed to load players (HTTP %d)." % code))
	)


func admin_set_player_ban(target_uid: String, should_ban: bool, reason: String) -> void:
	if not is_admin or not is_configured:
		admin_action_finished.emit(false, "Admin access required.")
		return
	var now_stamp: String = Time.get_datetime_string_from_system(true)
	var updates: Dictionary = {
		"banned": should_ban,
		"banReason": reason.strip_edges().left(300) if should_ban else "",
		"bannedAt": now_stamp if should_ban else "",
		"bannedBy": uid if should_ban else "",
	}
	var mask: String = _build_update_mask(updates.keys())
	var url: String = "%s/players/%s?%s" % [_firestore_base(), target_uid.uri_encode(), mask]
	var payload: String = JSON.stringify({"fields": _to_firestore_fields(updates)})
	_do_request(url, HTTPClient.METHOD_PATCH, _auth_headers(), payload, func(ok: bool, code: int, data: Variant) -> void:
		if ok and code == 200:
			admin_action_finished.emit(true, "Player %s successfully." % ("BANNED" if should_ban else "UNBANNED"))
			admin_fetch_players()
		else:
			admin_action_finished.emit(false, _parse_firestore_error(data, "Ban update failed (HTTP %d)." % code))
	)


func admin_fetch_appeals() -> void:
	if not is_admin or not is_configured:
		admin_action_finished.emit(false, "Admin access required.")
		return
	var url: String = "%s/ban_appeals?pageSize=200" % _firestore_base()
	_do_request(url, HTTPClient.METHOD_GET, _auth_headers(), "", func(ok: bool, code: int, data: Variant) -> void:
		var out: Array[Dictionary] = []
		if ok and code == 200 and (data is Dictionary):
			var docs: Variant = (data as Dictionary).get("documents", [])
			if docs is Array:
				for item: Variant in docs:
					if item is Dictionary:
						var parsed: Dictionary = _from_firestore_doc(item as Dictionary)
						parsed["_doc_id"] = str((item as Dictionary).get("name", "")).get_file()
						out.append(parsed)
			admin_appeals_loaded.emit(out)
		else:
			admin_action_finished.emit(false, _parse_firestore_error(data, "Failed to load appeals (HTTP %d)." % code))
	)


func admin_resolve_appeal(appeal_id: String, target_uid: String, approve: bool, admin_note: String) -> void:
	if not is_admin or not is_configured:
		admin_action_finished.emit(false, "Admin access required.")
		return
	var updates: Dictionary = {
		"status": "approved" if approve else "rejected",
		"adminNote": admin_note.strip_edges().left(400),
		"reviewedAt": int(Time.get_unix_time_from_system()),
		"reviewedBy": uid,
	}
	var mask: String = _build_update_mask(updates.keys())
	var url: String = "%s/ban_appeals/%s?%s" % [_firestore_base(), appeal_id.uri_encode(), mask]
	var payload: String = JSON.stringify({"fields": _to_firestore_fields(updates)})
	_do_request(url, HTTPClient.METHOD_PATCH, _auth_headers(), payload, func(ok: bool, code: int, data: Variant) -> void:
		if ok and code == 200:
			if approve and not target_uid.is_empty():
				admin_set_player_ban(target_uid, false, "")
			admin_action_finished.emit(true, "Appeal %s." % ("approved & player unbanned" if approve else "rejected"))
			admin_fetch_appeals()
		else:
			admin_action_finished.emit(false, _parse_firestore_error(data, "Could not resolve appeal (HTTP %d)." % code))
	)


# --- JSON / Firestore Value Codecs ---
func _build_update_mask(keys: Array) -> String:
	var parts: Array[String] = []
	for k: Variant in keys:
		parts.append("updateMask.fieldPaths=%s" % str(k).uri_encode())
	return "&".join(parts)


func _serialize_car_config(cfg: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k: String in cfg.keys():
		var v: Variant = cfg[k]
		if v is Color:
			out[k] = (v as Color).to_html(false)
		else:
			out[k] = v
	return out


func deserialize_car_config(raw: Dictionary) -> Dictionary:
	var out: Dictionary = GameSettings.DEFAULT_CAR.duplicate(true)
	for k: String in raw.keys():
		if k in ["body_color", "accent_color", "rim_color", "underglow_color"] and raw[k] is String:
			out[k] = Color.from_string(str(raw[k]), out[k] as Color)
		else:
			out[k] = raw[k]
	return out


func _to_firestore_fields(d: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k: String in d.keys():
		out[k] = _to_firestore_val(d[k])
	return out


func _to_firestore_val(v: Variant) -> Dictionary:
	if v is bool:
		return {"booleanValue": v}
	elif v is int:
		return {"integerValue": str(v)}
	elif v is float:
		return {"doubleValue": v}
	elif v is String:
		return {"stringValue": v}
	elif v is Color:
		return {"stringValue": (v as Color).to_html(false)}
	elif v is Dictionary:
		return {"mapValue": {"fields": _to_firestore_fields(v as Dictionary)}}
	elif v is Array:
		var arr: Array = []
		for item: Variant in (v as Array):
			arr.append(_to_firestore_val(item))
		return {"arrayValue": {"values": arr}}
	elif v == null:
		return {"nullValue": null}
	return {"stringValue": str(v)}


func _from_firestore_doc(doc: Dictionary) -> Dictionary:
	var fields: Variant = doc.get("fields", {})
	if not (fields is Dictionary):
		return {}
	return _from_firestore_map(fields as Dictionary)


func _from_firestore_map(fields: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k: String in fields.keys():
		var fv: Variant = fields[k]
		if fv is Dictionary:
			out[k] = _from_firestore_val(fv as Dictionary)
	return out


func _from_firestore_val(fv: Dictionary) -> Variant:
	if fv.has("booleanValue"):
		return bool(fv["booleanValue"])
	elif fv.has("integerValue"):
		return int(str(fv["integerValue"]))
	elif fv.has("doubleValue"):
		return float(fv["doubleValue"])
	elif fv.has("stringValue"):
		return str(fv["stringValue"])
	elif fv.has("mapValue"):
		var mv: Dictionary = fv["mapValue"]
		var mf: Variant = mv.get("fields", {})
		return _from_firestore_map(mf as Dictionary) if mf is Dictionary else {}
	elif fv.has("arrayValue"):
		var av: Dictionary = fv["arrayValue"]
		var out: Array = []
		var vals: Variant = av.get("values", [])
		if vals is Array:
			for it: Variant in vals:
				if it is Dictionary:
					out.append(_from_firestore_val(it as Dictionary))
		return out
	return null


func _parse_firebase_error(data: Variant, fallback: String) -> String:
	if data is Dictionary:
		var err_obj: Variant = (data as Dictionary).get("error", {})
		if err_obj is Dictionary:
			var msg: String = str((err_obj as Dictionary).get("message", ""))
			match msg:
				"EMAIL_EXISTS":
					return "An account with this email already exists."
				"INVALID_LOGIN_CREDENTIALS", "EMAIL_NOT_FOUND", "INVALID_PASSWORD":
					return "Incorrect email or password."
				"USER_DISABLED":
					return "This account has been disabled by the administrator."
				"TOO_MANY_ATTEMPTS_TRY_LATER":
					return "Too many attempts. Please wait a minute and try again."
				"INVALID_EMAIL":
					return "Please enter a valid email address."
				"WEAK_PASSWORD : Password should be at least 6 characters":
					return "Password must be at least 6 characters."
				_:
					if not msg.is_empty():
						return msg
	return fallback


func _parse_firestore_error(data: Variant, fallback: String) -> String:
	if data is Dictionary:
		var err_obj: Variant = (data as Dictionary).get("error", {})
		if err_obj is Dictionary:
			var msg: String = str((err_obj as Dictionary).get("message", ""))
			if not msg.is_empty():
				return msg
	return fallback


func _do_request(url: String, method: int, headers: Array, body: String, callback: Callable) -> void:
	var req := HTTPRequest.new()
	req.timeout = 18.0
	req.use_threads = true
	add_child(req)
	_active_reqs.append(req)
	req.request_completed.connect(func(result: int, response_code: int, _resp_headers: PackedStringArray, resp_body: PackedByteArray) -> void:
		_active_reqs.erase(req)
		req.queue_free()
		var ok: bool = (result == HTTPRequest.RESULT_SUCCESS)
		var parsed: Variant = null
		if resp_body.size() > 0:
			parsed = JSON.parse_string(resp_body.get_string_from_utf8())
		callback.call(ok, response_code, parsed)
	)
	var hdrs := PackedStringArray(headers)
	var err: Error = req.request(url, hdrs, method, body)
	if err != OK:
		_active_reqs.erase(req)
		req.queue_free()
		callback.call(false, 0, null)
