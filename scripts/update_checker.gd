class_name UpdateChecker
extends Node
## Lightweight non-blocking GitHub Releases update checker.
## Compares local APP_VERSION against the latest published RaceBall release tag
## and lets users jump straight to the matching Windows (.exe) or Android (.apk) download.

signal update_available(latest_tag: String, download_url: String)
signal up_to_date(current_tag: String)
signal check_failed(reason: String)

const RELEASES_API := "https://api.github.com/repos/sidharthprem310/raceball-game/releases/latest"
const RELEASES_PAGE := "https://github.com/sidharthprem310/raceball-game/releases/latest"

var _http: HTTPRequest
var _checking: bool = false


func _ready() -> void:
	_http = HTTPRequest.new()
	_http.timeout = 8.0
	add_child(_http)
	_http.request_completed.connect(_on_request_completed)


func check_now() -> void:
	if _checking or _http == null:
		return
	_checking = true
	var headers := PackedStringArray(["Accept: application/vnd.github+json", "User-Agent: RaceBall-Game"])
	var err: Error = _http.request(RELEASES_API, headers)
	if err != OK:
		_checking = false
		check_failed.emit("Offline / unable to reach GitHub.")


func _on_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_checking = false
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		check_failed.emit("Could not check updates (offline).")
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not (parsed is Dictionary):
		check_failed.emit("Invalid update response.")
		return

	var data: Dictionary = parsed
	var latest_tag: String = str(data.get("tag_name", "")).strip_edges()
	var current_tag: String = GameSettings.APP_VERSION
	if latest_tag.is_empty():
		up_to_date.emit(current_tag)
		return

	if _is_newer_version(latest_tag, current_tag):
		var target_url: String = str(data.get("html_url", RELEASES_PAGE))
		var is_android: bool = OS.has_feature("android")
		var assets_var: Variant = data.get("assets", [])
		if assets_var is Array:
			for item: Variant in assets_var:
				if item is Dictionary:
					var asset: Dictionary = item
					var aname: String = str(asset.get("name", "")).to_lower()
					if (is_android and aname.ends_with(".apk")) or (not is_android and aname.ends_with(".exe")):
						target_url = str(asset.get("browser_download_url", target_url))
						break
		update_available.emit(latest_tag, target_url)
	else:
		up_to_date.emit(current_tag)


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
