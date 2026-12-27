class_name NetworkManager
extends Node
## Secure LAN Multiplayer Manager (ENet UDP + Region-Wise Room Discovery):
## - Host creates rooms with Name, Region, Host Name & optional Private PIN/Key
## - UDP broadcast beacon advertises rooms (NEVER broadcasts the PIN!)
## - Clients discover rooms filtered by Region and join Public or PIN-locked Private rooms
## - Anti-Bot Shield:
##     * Challenge-Response SHA-256 auth (no plaintext PIN sent over the wire)
##     * Strictly 1v1 human vs human (AI bots banned in multiplayer rooms)
##     * 3-strike failed PIN auto-ban (5 min per IP)
##     * Packet rate-limiting & flood-kick protection
##     * Strict sender-ID & finite/bounds payload sanitization

signal status_changed(message: String, connected: bool)
signal peer_changed(peer_count: int)
signal rooms_updated(rooms: Array[Dictionary])
signal security_alert(message: String)
signal peer_authenticated(peer_id: int)
signal peer_auth_rejected(peer_id: int, reason: String)

const DEFAULT_PORT := 7777
const DISCOVERY_PORT := 7778
const PROTOCOL_VERSION := "RB1"
const MAX_FAILED_PIN_ATTEMPTS := 3
const BAN_DURATION_SECONDS := 300.0
const AUTH_TIMEOUT_SECONDS := 8.0
const MAX_PACKETS_PER_SEC := 45
const ROOM_STALE_SECONDS := 4.5
const BEACON_INTERVAL := 1.0

const REGIONS: Array[String] = [
	"All Regions",
	"Asia",
	"Europe",
	"North America",
	"South America",
	"Oceania",
	"Middle East & Africa",
]

# Persisted across scene transitions (HomeScreen <-> Arena) via static state
static var s_is_hosting: bool = false
static var s_is_client: bool = false
static var s_room_name: String = "RaceBall Room 1"
static var s_host_name: String = "Player 1"
static var s_region: String = "Asia"
static var s_port: int = DEFAULT_PORT
static var s_team_size: int = 1 # Players per team (1, 2, 3, 5, 7)
static var s_private_key: String = "" # Never broadcast or logged!
static var s_join_key: String = ""
static var s_remote_peer_id: int = 0
static var s_authenticated_peer_id: int = 0
static var s_authenticated_peers: Dictionary = {} # peer_id -> public card {code, name, level, xp, team, role}
static var s_banned_ips: Dictionary = {} # ip -> unban_unix_time
static var s_failed_attempts: Dictionary = {} # ip -> count

var is_hosting: bool:
	get: return s_is_hosting
var is_client: bool:
	get: return s_is_client
var remote_peer_id: int:
	get: return s_remote_peer_id
var authenticated_peer_id: int:
	get: return s_authenticated_peer_id
var room_name: String:
	get: return s_room_name
var region: String:
	get: return s_region
var is_private_room: bool:
	get: return not s_private_key.strip_edges().is_empty()

var _peer: ENetMultiplayerPeer
var _beacon_tx: PacketPeerUDP
var _beacon_rx: PacketPeerUDP
var _beacon_timer: float = 0.0
var _discovery_active: bool = false
var _discovered_rooms: Dictionary = {} # "ip:port" -> dict

# Per-peer anti-bot state
var _pending_nonces: Dictionary = {} # peer_id -> {nonce, deadline, ip}
var _packet_counts: Dictionary = {} # peer_id -> count
var _rate_reset_timer: float = 0.0
var _crypto: Crypto = Crypto.new()


func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

	# Keep existing ENet peer alive across HomeScreen -> Arena scene change
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		_peer = multiplayer.multiplayer_peer as ENetMultiplayerPeer
		if s_is_hosting:
			_setup_beacon_tx()


func _exit_tree() -> void:
	stop_discovery()
	_close_beacon_tx()


func _process(delta: float) -> void:
	_prune_expired_bans()

	if s_is_hosting:
		_beacon_timer += delta
		if _beacon_timer >= BEACON_INTERVAL:
			_beacon_timer = 0.0
			_broadcast_room_beacon()
		_check_auth_timeouts()

	if _discovery_active:
		_poll_room_beacons()

	# Reset per-peer rate-limit counters every 1.0s
	_rate_reset_timer += delta
	if _rate_reset_timer >= 1.0:
		_rate_reset_timer = 0.0
		_packet_counts.clear()


func host_room(r_name: String, h_name: String, r_region: String, private_pin: String, port: int = DEFAULT_PORT, team_size: int = 1) -> bool:
	if not FirebaseAuth.can_play_multiplayer():
		status_changed.emit("Sign in with an authorized, unbanned account to host multiplayer!", false)
		return false
	disconnect_session()
	var clean_name: String = r_name.strip_edges().left(32)
	if clean_name.is_empty():
		clean_name = "RaceBall Room"
	var clean_host: String = h_name.strip_edges().left(20)
	if clean_host.is_empty():
		clean_host = "Host"
	var clean_region: String = r_region if r_region in REGIONS and r_region != "All Regions" else "Asia"
	var safe_port: int = clampi(port, 1024, 65535)
	var safe_team_size: int = clampi(team_size, 1, 7)
	var max_remote_humans: int = maxi(safe_team_size * 2 - 1, 1)

	_peer = ENetMultiplayerPeer.new()
	# Scales cleanly for 1v1, 2v2, 3v3, 5v5, 7v7 human-only PvP rooms (bots banned!)
	var err: Error = _peer.create_server(safe_port, max_remote_humans)
	if err != OK:
		status_changed.emit("Host failed (port %d in use?)" % safe_port, false)
		return false

	multiplayer.multiplayer_peer = _peer
	s_is_hosting = true
	s_is_client = false
	s_room_name = clean_name
	s_host_name = clean_host
	s_region = clean_region
	s_port = safe_port
	s_team_size = safe_team_size
	s_private_key = private_pin.strip_edges().left(16)
	s_remote_peer_id = 0
	s_authenticated_peer_id = 0
	s_authenticated_peers.clear()
	_setup_beacon_tx()
	_broadcast_room_beacon()

	var lock_tag: String = "PRIVATE [PIN]" if is_private_room else "PUBLIC"
	status_changed.emit("Hosting %s %dv%d '%s' (%s) at %s:%d" % [lock_tag, s_team_size, s_team_size, s_room_name, s_region, get_local_ip(), s_port], true)
	peer_changed.emit(1)
	return true


func join_room(ip: String, port: int = DEFAULT_PORT, private_pin: String = "") -> bool:
	if not FirebaseAuth.can_play_multiplayer():
		status_changed.emit("Sign in with an authorized, unbanned account to join multiplayer!", false)
		return false
	disconnect_session()
	var target_ip: String = ip.strip_edges()
	if target_ip.is_empty():
		target_ip = "127.0.0.1"
	if is_ip_banned(target_ip):
		status_changed.emit("Access denied: this IP is temporarily banned.", false)
		return false

	var safe_port: int = clampi(port, 1024, 65535)
	_peer = ENetMultiplayerPeer.new()
	var err: Error = _peer.create_client(target_ip, safe_port)
	if err != OK:
		status_changed.emit("Join failed: invalid address", false)
		return false

	multiplayer.multiplayer_peer = _peer
	s_is_hosting = false
	s_is_client = true
	s_port = safe_port
	s_join_key = private_pin.strip_edges().left(16)
	s_remote_peer_id = 0
	s_authenticated_peer_id = 0
	status_changed.emit("Connecting securely to %s:%d..." % [target_ip, safe_port], false)
	return true


func disconnect_session() -> void:
	_close_beacon_tx()
	_pending_nonces.clear()
	_packet_counts.clear()
	if _peer != null:
		_peer.close()
		_peer = null
	if multiplayer.multiplayer_peer != null:
		multiplayer.multiplayer_peer = null
	s_is_hosting = false
	s_is_client = false
	s_remote_peer_id = 0
	s_authenticated_peer_id = 0
	s_authenticated_peers.clear()
	s_join_key = ""
	peer_changed.emit(0)
	status_changed.emit("Offline", false)


func is_active() -> bool:
	return s_is_hosting or s_is_client


func is_server_authority() -> bool:
	return not s_is_client


func get_local_ip() -> String:
	for addr: String in IP.get_local_addresses():
		if addr.begins_with("192.168.") or addr.begins_with("10.") or addr.begins_with("172."):
			return addr
	return "127.0.0.1"


# --- Region-Wise LAN Room Discovery (UDP Broadcast) ---
func start_discovery() -> void:
	if _discovery_active:
		return
	_beacon_rx = PacketPeerUDP.new()
	var err: Error = _beacon_rx.bind(DISCOVERY_PORT)
	if err != OK:
		_beacon_rx = null
		status_changed.emit("Room scan busy (another instance scanning).", false)
		return
	_discovery_active = true
	_discovered_rooms.clear()


func stop_discovery() -> void:
	_discovery_active = false
	if _beacon_rx != null:
		_beacon_rx.close()
		_beacon_rx = null


func get_discovered_rooms(region_filter: String = "All Regions") -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var now: float = Time.get_unix_time_from_system()
	for k: String in _discovered_rooms.keys():
		var info: Dictionary = _discovered_rooms[k]
		if now - float(info.get("last_seen", 0.0)) > ROOM_STALE_SECONDS:
			continue
		if region_filter != "All Regions" and str(info.get("region", "")) != region_filter:
			continue
		out.append(info)
	return out


func _setup_beacon_tx() -> void:
	_close_beacon_tx()
	_beacon_tx = PacketPeerUDP.new()
	_beacon_tx.set_broadcast_enabled(true)
	_beacon_tx.set_dest_address("255.255.255.255", DISCOVERY_PORT)


func _close_beacon_tx() -> void:
	if _beacon_tx != null:
		_beacon_tx.close()
		_beacon_tx = null


func _broadcast_room_beacon() -> void:
	if _beacon_tx == null or not s_is_hosting:
		return
	# NEVER include the private PIN/Key, achievements, or private stats in broadcast beacons!
	var payload: Dictionary = {
		"v": PROTOCOL_VERSION,
		"name": s_room_name,
		"host": s_host_name,
		"region": s_region,
		"port": s_port,
		"private": is_private_room,
		"team_size": s_team_size,
		"players": 1 + s_authenticated_peers.size(),
		"max_players": s_team_size * 2,
		"bots_allowed": false,
	}
	var bytes: PackedByteArray = JSON.stringify(payload).to_utf8_buffer()
	_beacon_tx.put_packet(bytes)


func _poll_room_beacons() -> void:
	if _beacon_rx == null:
		return
	var changed: bool = false
	var now: float = Time.get_unix_time_from_system()
	while _beacon_rx.get_available_packet_count() > 0:
		var raw: PackedByteArray = _beacon_rx.get_packet()
		if raw.size() > 512:
			continue # Drop oversized/spoofed packets
		var sender_ip: String = _beacon_rx.get_packet_ip()
		if is_ip_banned(sender_ip):
			continue
		var parsed: Variant = JSON.parse_string(raw.get_string_from_utf8())
		if not (parsed is Dictionary):
			continue
		var d: Dictionary = parsed
		if str(d.get("v", "")) != PROTOCOL_VERSION:
			continue
		if bool(d.get("bots_allowed", false)):
			continue
		var r_port: int = clampi(int(d.get("port", DEFAULT_PORT)), 1024, 65535)
		var key_id: String = "%s:%d" % [sender_ip, r_port]
		d["ip"] = sender_ip
		d["port"] = r_port
		d["last_seen"] = now
		_discovered_rooms[key_id] = d
		changed = true

	# Prune stale rooms
	var stale: Array[String] = []
	for k: String in _discovered_rooms.keys():
		var info: Dictionary = _discovered_rooms[k]
		if now - float(info.get("last_seen", 0.0)) > ROOM_STALE_SECONDS:
			stale.append(k)
	for k: String in stale:
		_discovered_rooms.erase(k)
		changed = true

	if changed:
		rooms_updated.emit(get_discovered_rooms("All Regions"))


# --- Anti-Bot Challenge-Response Authentication & Rate Limiting ---
func create_auth_challenge(peer_id: int) -> String:
	var ip: String = _get_peer_ip(peer_id)
	var nonce: String = _crypto.generate_random_bytes(16).hex_encode()
	_pending_nonces[peer_id] = {
		"nonce": nonce,
		"deadline": Time.get_unix_time_from_system() + AUTH_TIMEOUT_SECONDS,
		"ip": ip,
	}
	return nonce


func compute_auth_proof(nonce: String, pin: String) -> String:
	var msg: String = "%s:%s:%s" % [PROTOCOL_VERSION, nonce, pin.strip_edges()]
	var hc := HashingContext.new()
	hc.start(HashingContext.HASH_SHA256)
	hc.update(msg.to_utf8_buffer())
	return hc.finish().hex_encode()


func verify_auth_response(peer_id: int, proto: String, client_proof: String, is_bot_flag: bool) -> bool:
	if not s_is_hosting:
		return false
	var ip: String = _get_peer_ip(peer_id)
	if is_bot_flag:
		_ban_ip(ip, "Automated bot client blocked")
		call_deferred("_kick_peer", peer_id)
		peer_auth_rejected.emit(peer_id, "Bots are strictly banned in multiplayer rooms.")
		return false
	if is_ip_banned(ip):
		call_deferred("_kick_peer", peer_id)
		peer_auth_rejected.emit(peer_id, "IP is temporarily banned.")
		return false
	if proto != PROTOCOL_VERSION or not _pending_nonces.has(peer_id):
		_ban_ip(ip, "Invalid protocol / missing challenge")
		call_deferred("_kick_peer", peer_id)
		peer_auth_rejected.emit(peer_id, "Invalid handshake.")
		return false

	var entry: Dictionary = _pending_nonces[peer_id]
	var expected: String = compute_auth_proof(str(entry["nonce"]), s_private_key)
	_pending_nonces.erase(peer_id)

	if client_proof != expected:
		var fails: int = int(s_failed_attempts.get(ip, 0)) + 1
		s_failed_attempts[ip] = fails
		if fails >= MAX_FAILED_PIN_ATTEMPTS:
			_ban_ip(ip, "Too many wrong room PIN attempts")
		else:
			security_alert.emit("Rejected wrong PIN from %s (%d/%d)" % [ip, fails, MAX_FAILED_PIN_ATTEMPTS])
		call_deferred("_kick_peer", peer_id)
		peer_auth_rejected.emit(peer_id, "Wrong private room key (PIN).")
		return false

	# Authenticated human peer!
	s_failed_attempts.erase(ip)
	s_authenticated_peer_id = peer_id
	s_remote_peer_id = peer_id
	s_authenticated_peers[peer_id] = {"name": "Player", "level": 1, "xp": 0, "code": "", "team": "b" if (s_authenticated_peers.size() % 2 == 0) else "a"}
	peer_authenticated.emit(peer_id)
	status_changed.emit("Verified human player joined! (%d/%d)" % [1 + s_authenticated_peers.size(), s_team_size * 2], true)
	return true


func allow_game_packet(sender_id: int) -> bool:
	if s_is_hosting:
		if sender_id == 0 or (sender_id != s_authenticated_peer_id and not s_authenticated_peers.has(sender_id)):
			return false
	var count: int = int(_packet_counts.get(sender_id, 0)) + 1
	_packet_counts[sender_id] = count
	if count > MAX_PACKETS_PER_SEC:
		var ip: String = _get_peer_ip(sender_id)
		_ban_ip(ip, "Packet flood / bot spam detected")
		_kick_peer(sender_id)
		return false
	return true


func sanitize_car_state(xf: Transform3D, vel: Vector3) -> bool:
	if not xf.origin.is_finite() or not vel.is_finite():
		return false
	var dims: Dictionary = GameSettings.get_field_dimensions()
	var max_x: float = float(dims.get("width", 64.0)) * 0.5 + 8.0
	var max_z: float = float(dims.get("length", 96.0)) * 0.5 + float(dims.get("goal_depth", 7.0)) + 8.0
	var max_y: float = float(dims.get("wall_height", 16.0)) + 8.0
	if absf(xf.origin.x) > max_x or xf.origin.y < -6.0 or xf.origin.y > max_y or absf(xf.origin.z) > max_z:
		return false
	if vel.length() > 65.0:
		return false
	return true


func is_ip_banned(ip: String) -> bool:
	if not s_banned_ips.has(ip):
		return false
	if Time.get_unix_time_from_system() >= float(s_banned_ips[ip]):
		s_banned_ips.erase(ip)
		return false
	return true


func get_banned_count() -> int:
	_prune_expired_bans()
	return s_banned_ips.size()


func clear_bans() -> void:
	s_banned_ips.clear()
	s_failed_attempts.clear()
	security_alert.emit("Ban list cleared.")


func _prune_expired_bans() -> void:
	var now: float = Time.get_unix_time_from_system()
	var expired: Array[String] = []
	for ip: String in s_banned_ips.keys():
		if now >= float(s_banned_ips[ip]):
			expired.append(ip)
	for ip: String in expired:
		s_banned_ips.erase(ip)


func _ban_ip(ip: String, reason: String) -> void:
	if ip.is_empty():
		return
	s_banned_ips[ip] = Time.get_unix_time_from_system() + BAN_DURATION_SECONDS
	security_alert.emit("BANNED %s (5m): %s" % [ip, reason])


func _get_peer_ip(peer_id: int) -> String:
	if _peer == null or peer_id <= 0:
		return ""
	var ep := _peer.get_peer(peer_id)
	if ep != null:
		return ep.get_remote_address()
	return ""


func _kick_peer(peer_id: int) -> void:
	if _peer != null and peer_id > 1:
		_peer.disconnect_peer(peer_id, true)
	if s_authenticated_peer_id == peer_id:
		s_authenticated_peer_id = 0
	if s_remote_peer_id == peer_id:
		s_remote_peer_id = 0


func _check_auth_timeouts() -> void:
	var now: float = Time.get_unix_time_from_system()
	var timed_out: Array[int] = []
	for pid: int in _pending_nonces.keys():
		var entry: Dictionary = _pending_nonces[pid]
		if now > float(entry["deadline"]):
			timed_out.append(pid)
	for pid: int in timed_out:
		var entry: Dictionary = _pending_nonces[pid]
		_pending_nonces.erase(pid)
		_ban_ip(str(entry["ip"]), "Auth handshake timeout (bot suspected)")
		_kick_peer(pid)


func _on_peer_connected(id: int) -> void:
	if s_is_hosting:
		var ip: String = _get_peer_ip(id)
		if is_ip_banned(ip):
			_kick_peer(id)
			return
		# Keep peer unauthenticated until challenge-response passes
		if s_authenticated_peers.size() >= maxi(s_team_size * 2 - 1, 1):
			_kick_peer(id) # Room full for selected team size (e.g. 5v5 = 10 humans max)
			return
		status_changed.emit("Verifying connecting player #%d..." % id, true)
	else:
		s_remote_peer_id = id
		peer_changed.emit(2)


func _on_peer_disconnected(id: int) -> void:
	_pending_nonces.erase(id)
	s_authenticated_peers.erase(id)
	if s_authenticated_peer_id == id:
		s_authenticated_peer_id = int(s_authenticated_peers.keys()[0]) if not s_authenticated_peers.is_empty() else 0
	if s_remote_peer_id == id:
		s_remote_peer_id = s_authenticated_peer_id
	peer_changed.emit(1 + s_authenticated_peers.size() if s_is_hosting else 0)
	status_changed.emit("Peer #%d disconnected." % id, s_is_hosting)


func _on_connected_to_server() -> void:
	s_remote_peer_id = 1
	peer_changed.emit(2)
	status_changed.emit("Authenticating with room host...", false)


func _on_connection_failed() -> void:
	disconnect_session()
	status_changed.emit("Connection failed (check IP/Port/PIN).", false)


func _on_server_disconnected() -> void:
	disconnect_session()
	status_changed.emit("Host closed room or rejected connection.", false)
