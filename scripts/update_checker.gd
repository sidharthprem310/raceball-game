class_name UpdateChecker
extends Node
## Lightweight non-blocking GitHub Releases update checker.
## Uses threaded HTTPRequest with generous timeout + automatic redirect fallback
## so slower connections or API rate limits do not falsely report "offline".

signal update_available(latest_tag: String, download_url: String)
signal up_to_date(current_tag: String)
signal check_failed(reason: String)

const RELEASES_API := "https://api.github.com/repos/sidharthprem310/raceball-game/releases/latest"
const RELEASES_PAGE := "https://github.com/sidharthprem310/raceball-game/releases/latest"

var _http: HTTPRequest
var _checking: bool = false
var _using_fallback: bool = false


func _ready() -> void:
	_http = HTTPRequest.new()
	_http.timeout = 20.0
	_http.use_threads = true
	_http.max_redirects = 5
	add_child(_http)
	_http.request_completed.connect(_on_request_completed)


func check_now() -> void:
	if _checking or _http == null:
		return
	_checking = true
	_using_fallback = false
	var headers := PackedStringArray([
		"Accept: application/vnd.github+json",
		"User-Agent: RaceBall-Game/" + GameSettings.APP_VERSION,
	])
	var err: Error = _http.request(RELEASES_API, headers)
	if err != OK:
		_checking = false
		check_failed.emit("Unable to start update check (err %d)." % int(err))


func _try_fallback_redirect() -> void:
	_using_fallback = true
	var headers := PackedStringArray(["User-Agent: RaceBall-Game/" + GameSettings.APP_VERSION])
	var prev_redirects: int = _http.max_redirects
	_http.max_redirects = 0
	var err: Error = _http.request(RELEASES_PAGE, headers, HTTPClient.METHOD_HEAD)
	_http.max_redirects = prev_redirects
	if err != OK:
		_checking = false
		check_failed.emit("Could not reach GitHub Releases.")


func _on_request_completed(result: int, response_code: int, headers: PackedStringArray, body: PackedByteArray) -> void:
	if _using_fallback:
		_checking = false
		if result == HTTPRequest.RESULT_SUCCESS and (response_code == 301 or response_code == 302):
			for h: String in headers:
				if h.to_lower().begins_with("location:"):
					var loc: String = h.substr(9).strip_edges()
					var idx: int = loc.rfind("/tag/")
					if idx >= 0:
						var tag: String = loc.substr(idx + 5).strip_edges()
						_evaluate_tag(tag, loc, [])
						return
		check_failed.emit("GitHub check failed (%s, HTTP %d)." % [_result_name(result), response_code])
		return

	if result != HTTPRequest.RESULT_SUCCESS or response_code == 403 or response_code == 429:
		if response_code == 403 or response_code == 429:
			_try_fallback_redirect()
			return
		_checking = false
		check_failed.emit("Update check failed: %s." % _result_name(result))
		return

	_checking = false
	if response_code != 200:
		check_failed.emit("GitHub returned HTTP %d." % response_code)
		return

	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not (parsed is Dictionary):
		check_failed.emit("Invalid update response.")
		return

	var data: Dictionary = parsed
	var latest_tag: String = str(data.get("tag_name", "")).strip_edges()
	var html_url: String = str(data.get("html_url", RELEASES_PAGE))
	var assets_var: Variant = data.get("assets", [])
	var assets_arr: Array = assets_var if assets_var is Array else []
	_evaluate_tag(latest_tag, html_url, assets_arr)


func _evaluate_tag(latest_tag: String, fallback_url: String, assets_arr: Array) -> void:
	var current_tag: String = GameSettings.APP_VERSION
	if latest_tag.is_empty():
		up_to_date.emit(current_tag)
		return
	if _is_newer_version(latest_tag, current_tag):
		var target_url: String = fallback_url
		var is_android: bool = OS.has_feature("android")
		for item: Variant in assets_arr:
			if item is Dictionary:
				var asset: Dictionary = item
				var aname: String = str(asset.get("name", "")).to_lower()
				if (is_android and aname.ends_with(".apk")) or (not is_android and aname.ends_with(".exe")):
					target_url = str(asset.get("browser_download_url", target_url))
					break
		update_available.emit(latest_tag, target_url)
	else:
		up_to_date.emit(current_tag)


func _result_name(code: int) -> String:
	match code:
		HTTPRequest.RESULT_TIMEOUT:
			return "Timed out"
		HTTPRequest.RESULT_CANT_RESOLVE:
			return "DNS lookup failed"
		HTTPRequest.RESULT_CANT_CONNECT:
			return "Cannot connect"
		HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR:
			return "TLS/SSL error"
		HTTPRequest.RESULT_NO_RESPONSE:
			return "No response"
		_:
			return "Network error (%d)" % code


func _is_newer_version(remote_tag: String, local_tag: String) -> bool:
	var r: Array[int] = _parse_semver(remote_tag)
	var l: Array[int] = _parse_semver(local_tag)
	for i in range(3):
		if r[i] > l[i]:
			return true
		if r[i] < l[i]:
			return false
	return false


func _parse_semver(tag: String) -> Array[int]:
	var cleaned: String = tag.strip_edges().trim_prefix("v").trim_prefix("V")
	var parts: PackedStringArray = cleaned.split(".")
	var out: Array[int] = [0, 0, 0]
	for i in range(mini(parts.size(), 3)):
		var seg: String = parts[i].split("-")[0]
		out[i] = int(seg) if seg.is_valid_int() else 0
	return out
