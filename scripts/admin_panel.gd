class_name AdminPanel
extends VBoxContainer
## Separate Developer / Admin Panel for RaceBall (Sidharth Prem).
## Strictly gated by Firestore `admins/{uid}` + server-side Security Rules.
## Features:
## - View & search all registered players, status, level/XP, stats, and ban details
## - Ban any player with a reason (cheat / abuse / etc.) or Revoke an active ban
## - Review player Ban Appeals ("Request Admin to Revoke Ban"), add note, Approve & Unban or Reject

signal toast_requested(msg: String)
signal spectate_requested(target_uid: String, target_name: String)

var _tab_players_btn: Button
var _tab_appeals_btn: Button
var _players_view: VBoxContainer
var _appeals_view: VBoxContainer
var _players_list: VBoxContainer
var _appeals_list: VBoxContainer
var _search_input: LineEdit
var _status_lbl: Label
var _summary_lbl: Label
var _all_players: Array[Dictionary] = []
var _all_appeals: Array[Dictionary] = []

var _ban_dialog: ConfirmationDialog
var _ban_reason_input: LineEdit
var _pending_ban_uid: String = ""
var _pending_ban_name: String = ""

var _style_card: StyleBoxFlat
var _style_btn: StyleBoxFlat
var _style_btn_primary: StyleBoxFlat
var _style_btn_danger: StyleBoxFlat


func _ready() -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_theme_constant_override("separation", 10)
	_init_styles()
	_build_ui()

	FirebaseAuth.admin_players_loaded.connect(_on_players_loaded)
	FirebaseAuth.admin_appeals_loaded.connect(_on_appeals_loaded)
	FirebaseAuth.admin_action_finished.connect(_on_action_finished)


func _init_styles() -> void:
	_style_card = StyleBoxFlat.new()
	_style_card.bg_color = Color(0.08, 0.13, 0.22, 0.90)
	_style_card.border_color = Color(0.28, 0.48, 0.80, 0.50)
	_style_card.set_border_width_all(1)
	_style_card.set_corner_radius_all(10)

	_style_btn = StyleBoxFlat.new()
	_style_btn.bg_color = Color(0.12, 0.19, 0.30, 0.95)
	_style_btn.set_corner_radius_all(8)
	_style_btn.content_margin_left = 12
	_style_btn.content_margin_right = 12
	_style_btn.content_margin_top = 8
	_style_btn.content_margin_bottom = 8

	_style_btn_primary = StyleBoxFlat.new()
	_style_btn_primary.bg_color = Color(0.16, 0.52, 0.96, 1.0)
	_style_btn_primary.set_corner_radius_all(8)
	_style_btn_primary.content_margin_left = 12
	_style_btn_primary.content_margin_right = 12
	_style_btn_primary.content_margin_top = 8
	_style_btn_primary.content_margin_bottom = 8

	_style_btn_danger = StyleBoxFlat.new()
	_style_btn_danger.bg_color = Color(0.76, 0.18, 0.22, 1.0)
	_style_btn_danger.set_corner_radius_all(8)
	_style_btn_danger.content_margin_left = 12
	_style_btn_danger.content_margin_right = 12
	_style_btn_danger.content_margin_top = 8
	_style_btn_danger.content_margin_bottom = 8


func _make_btn(txt: String, style: StyleBoxFlat) -> Button:
	var b := Button.new()
	b.text = txt
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_stylebox_override("normal", style)
	return b


func _build_ui() -> void:
	var hdr := Label.new()
	hdr.text = "Developer Admin Panel — Moderation & Ban Control"
	hdr.add_theme_font_size_override("font_size", 22)
	hdr.modulate = Color(1.0, 0.80, 0.26)
	hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(hdr)

	_summary_lbl = Label.new()
	_summary_lbl.text = "Players: —  |  Banned: —  |  Pending Appeals: —"
	_summary_lbl.modulate = Color(0.72, 0.88, 1.0)
	_summary_lbl.add_theme_font_size_override("font_size", 13)
	add_child(_summary_lbl)

	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 10)
	_tab_players_btn = _make_btn("Players & Bans", _style_btn_primary)
	_tab_appeals_btn = _make_btn("Ban Appeals", _style_btn)
	var btn_refresh := _make_btn("Refresh Data", _style_btn)
	_tab_players_btn.pressed.connect(func() -> void: _switch_subtab("players"))
	_tab_appeals_btn.pressed.connect(func() -> void: _switch_subtab("appeals"))
	btn_refresh.pressed.connect(refresh_all)
	tab_row.add_child(_tab_players_btn)
	tab_row.add_child(_tab_appeals_btn)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_row.add_child(sp)
	tab_row.add_child(btn_refresh)
	add_child(tab_row)

	_status_lbl = Label.new()
	_status_lbl.text = "Ready."
	_status_lbl.modulate = Color(0.55, 0.96, 0.66)
	_status_lbl.add_theme_font_size_override("font_size", 12)
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status_lbl)

	# --- Players Tab ---
	_players_view = VBoxContainer.new()
	_players_view.add_theme_constant_override("separation", 8)
	_search_input = LineEdit.new()
	_search_input.placeholder_text = "Search player by name, email, or friend code..."
	_search_input.text_changed.connect(func(_t: String) -> void: _render_players())
	_players_view.add_child(_search_input)
	_players_list = VBoxContainer.new()
	_players_list.add_theme_constant_override("separation", 8)
	_players_view.add_child(_players_list)
	add_child(_players_view)

	# --- Appeals Tab ---
	_appeals_view = VBoxContainer.new()
	_appeals_view.visible = false
	_appeals_view.add_theme_constant_override("separation", 8)
	_appeals_list = VBoxContainer.new()
	_appeals_list.add_theme_constant_override("separation", 8)
	_appeals_view.add_child(_appeals_list)
	add_child(_appeals_view)

	# Ban reason dialog
	_ban_dialog = ConfirmationDialog.new()
	_ban_dialog.title = "Ban Player"
	_ban_dialog.ok_button_text = "Confirm Ban"
	var bv := VBoxContainer.new()
	var bl := Label.new()
	bl.text = "Enter ban reason (shown to the player & used for appeal review):"
	bv.add_child(bl)
	_ban_reason_input = LineEdit.new()
	_ban_reason_input.placeholder_text = "e.g. Speed hack / Cheat detected in match"
	bv.add_child(_ban_reason_input)
	_ban_dialog.add_child(bv)
	_ban_dialog.confirmed.connect(func() -> void:
		if not _pending_ban_uid.is_empty():
			var r: String = _ban_reason_input.text.strip_edges()
			if r.is_empty():
				r = "Violation of fair-play policy (cheating detected)."
			_status_lbl.text = "Banning %s..." % _pending_ban_name
			FirebaseAuth.admin_set_player_ban(_pending_ban_uid, true, r)
			_pending_ban_uid = ""
			_pending_ban_name = ""
			_ban_reason_input.text = ""
	)
	add_child(_ban_dialog)


func _switch_subtab(tab_name: String) -> void:
	var show_players: bool = (tab_name == "players")
	_players_view.visible = show_players
	_appeals_view.visible = not show_players
	_tab_players_btn.add_theme_stylebox_override("normal", _style_btn_primary if show_players else _style_btn)
	_tab_appeals_btn.add_theme_stylebox_override("normal", _style_btn_primary if not show_players else _style_btn)


func refresh_all() -> void:
	if not FirebaseAuth.is_admin:
		_status_lbl.text = "Access denied: signed-in account is not an Admin."
		_status_lbl.modulate = Color(1.0, 0.45, 0.45)
		return
	_status_lbl.text = "Loading players and ban appeals from Firestore..."
	_status_lbl.modulate = Color(0.65, 0.90, 1.0)
	FirebaseAuth.admin_fetch_players()
	FirebaseAuth.admin_fetch_appeals()


func _on_players_loaded(players: Array[Dictionary]) -> void:
	_all_players = players
	_update_summary()
	_render_players()
	_status_lbl.text = "Loaded %d player accounts." % players.size()
	_status_lbl.modulate = Color(0.45, 1.0, 0.62)


func _on_appeals_loaded(appeals: Array[Dictionary]) -> void:
	_all_appeals = appeals
	_update_summary()
	_render_appeals()


func _on_action_finished(success: bool, message: String) -> void:
	_status_lbl.text = message
	_status_lbl.modulate = Color(0.45, 1.0, 0.62) if success else Color(1.0, 0.45, 0.45)
	toast_requested.emit(message)


func _update_summary() -> void:
	var banned_count: int = 0
	for p: Dictionary in _all_players:
		if bool(p.get("banned", false)):
			banned_count += 1
	var pending_count: int = 0
	for a: Dictionary in _all_appeals:
		if str(a.get("status", "pending")) == "pending":
			pending_count += 1
	if _summary_lbl != null:
		_summary_lbl.text = "Players: %d   |   Banned: %d   |   Pending Appeals: %d" % [_all_players.size(), banned_count, pending_count]


func _render_players() -> void:
	if _players_list == null:
		return
	for c: Node in _players_list.get_children():
		_players_list.remove_child(c)
		c.queue_free()

	var q: String = _search_input.text.strip_edges().to_lower() if _search_input != null else ""
	var shown: int = 0
	for p: Dictionary in _all_players:
		var pname: String = str(p.get("displayName", "Player"))
		var pemail: String = str(p.get("email", ""))
		var fcode: String = str(p.get("friendCode", ""))
		if not q.is_empty():
			if not (pname.to_lower().contains(q) or pemail.to_lower().contains(q) or fcode.to_lower().contains(q)):
				continue
		shown += 1

		var p_uid: String = str(p.get("uid", p.get("_doc_id", "")))
		var is_b: bool = bool(p.get("banned", false))
		var b_reason: String = str(p.get("banReason", ""))
		var p_stats: Dictionary = p.get("stats", {}) as Dictionary
		var xp_v: int = int(p.get("xp", 0))
		var lvl_v: int = int(p.get("level", 1))

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _style_card)
		var m := MarginContainer.new()
		m.add_theme_constant_override("margin_left", 12)
		m.add_theme_constant_override("margin_right", 12)
		m.add_theme_constant_override("margin_top", 10)
		m.add_theme_constant_override("margin_bottom", 10)
		card.add_child(m)

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 6)
		m.add_child(vb)

		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 10)
		var badge := Label.new()
		badge.text = "[BANNED]" if is_b else "[ACTIVE]"
		badge.modulate = Color(1.0, 0.36, 0.36) if is_b else Color(0.42, 1.0, 0.58)
		badge.custom_minimum_size = Vector2(78, 0)
		top.add_child(badge)

		var title := Label.new()
		title.text = "%s  (%s)  —  Lv.%d · %d XP" % [pname, fcode, lvl_v, xp_v]
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		top.add_child(title)
		vb.add_child(top)

		var meta := Label.new()
		meta.text = "Email: %s  |  Goals: %d  |  Wins: %d  |  Best Shot: %d KM/H" % [
			pemail if not pemail.is_empty() else "hidden",
			int(p_stats.get("goals_total", 0)),
			int(p_stats.get("wins_total", 0)),
			int(roundf(float(p_stats.get("max_shot_kmh", 0.0)))),
		]
		meta.add_theme_font_size_override("font_size", 12)
		meta.modulate = Color(0.75, 0.84, 0.94)
		meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(meta)

		if is_b and not b_reason.is_empty():
			var rl := Label.new()
			rl.text = "Ban Reason: %s" % b_reason
			rl.modulate = Color(1.0, 0.65, 0.45)
			rl.add_theme_font_size_override("font_size", 12)
			rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			vb.add_child(rl)

		var actions := HBoxContainer.new()
		actions.add_theme_constant_override("separation", 8)
		if p_uid == FirebaseAuth.uid:
			var self_lbl := Label.new()
			self_lbl.text = "(Your Admin Account)"
			self_lbl.modulate = Color(1.0, 0.84, 0.30)
			self_lbl.add_theme_font_size_override("font_size", 12)
			actions.add_child(self_lbl)
		elif is_b:
			var btn_unban := _make_btn("Revoke Ban (Unban)", _style_btn_primary)
			btn_unban.pressed.connect(func() -> void:
				_status_lbl.text = "Revoking ban for %s..." % pname
				FirebaseAuth.admin_set_player_ban(p_uid, false, "")
			)
			actions.add_child(btn_unban)
		else:
			var btn_ban := _make_btn("Ban Player", _style_btn_danger)
			btn_ban.pressed.connect(func() -> void:
				_pending_ban_uid = p_uid
				_pending_ban_name = pname
				_ban_dialog.title = "Ban %s" % pname
				_ban_reason_input.text = ""
				_ban_dialog.popup_centered()
			)
			actions.add_child(btn_ban)
		if p_uid != FirebaseAuth.uid:
			var btn_spec := _make_btn("Spectate (Invisible)", _style_btn)
			btn_spec.modulate = Color(0.50, 0.90, 1.0)
			btn_spec.pressed.connect(func() -> void:
				GameSettings.spectate_mode = true
				GameSettings.spectate_invisible = true
				GameSettings.spectate_target_uid = p_uid
				GameSettings.spectate_target_name = pname
				spectate_requested.emit(p_uid, pname)
			)
			actions.add_child(btn_spec)
		vb.add_child(actions)
		_players_list.add_child(card)

	if shown == 0:
		var empty := Label.new()
		empty.text = "No matching players found."
		empty.modulate = Color(0.72, 0.80, 0.90)
		_players_list.add_child(empty)


func _render_appeals() -> void:
	if _appeals_list == null:
		return
	for c: Node in _appeals_list.get_children():
		_appeals_list.remove_child(c)
		c.queue_free()

	if _all_appeals.is_empty():
		var empty := Label.new()
		empty.text = "No ban appeals submitted yet."
		empty.modulate = Color(0.72, 0.80, 0.90)
		_appeals_list.add_child(empty)
		return

	for a: Dictionary in _all_appeals:
		var status_s: String = str(a.get("status", "pending"))
		var doc_id: String = str(a.get("_doc_id", ""))
		var target_uid: String = str(a.get("uid", ""))
		var pname: String = str(a.get("displayName", "Player"))
		var fcode: String = str(a.get("friendCode", ""))
		var msg: String = str(a.get("message", ""))
		var b_reason: String = str(a.get("banReason", ""))
		var prev_note: String = str(a.get("adminNote", ""))

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", _style_card)
		var m := MarginContainer.new()
		m.add_theme_constant_override("margin_left", 12)
		m.add_theme_constant_override("margin_right", 12)
		m.add_theme_constant_override("margin_top", 10)
		m.add_theme_constant_override("margin_bottom", 10)
		card.add_child(m)

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 6)
		m.add_child(vb)

		var hdr := Label.new()
		hdr.text = "[%s]  %s (%s)" % [status_s.to_upper(), pname, fcode]
		hdr.modulate = Color(1.0, 0.82, 0.25) if status_s == "pending" else (Color(0.42, 1.0, 0.58) if status_s == "approved" else Color(1.0, 0.48, 0.48))
		vb.add_child(hdr)

		if not b_reason.is_empty():
			var rl := Label.new()
			rl.text = "Original Ban Reason: %s" % b_reason
			rl.add_theme_font_size_override("font_size", 12)
			rl.modulate = Color(1.0, 0.65, 0.45)
			rl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			vb.add_child(rl)

		var ml := Label.new()
		ml.text = "Player Appeal: \"%s\"" % msg
		ml.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(ml)

		if status_s == "pending":
			var note_in := LineEdit.new()
			note_in.placeholder_text = "Optional admin reply note..."
			vb.add_child(note_in)
			var btn_row := HBoxContainer.new()
			btn_row.add_theme_constant_override("separation", 8)
			var btn_ok := _make_btn("Approve & Unban", _style_btn_primary)
			btn_ok.pressed.connect(func() -> void:
				FirebaseAuth.admin_resolve_appeal(doc_id, target_uid, true, note_in.text)
			)
			var btn_no := _make_btn("Reject Appeal", _style_btn_danger)
			btn_no.pressed.connect(func() -> void:
				FirebaseAuth.admin_resolve_appeal(doc_id, target_uid, false, note_in.text)
			)
			btn_row.add_child(btn_ok)
			btn_row.add_child(btn_no)
			vb.add_child(btn_row)
		elif not prev_note.is_empty():
			var nl := Label.new()
			nl.text = "Admin Note: %s" % prev_note
			nl.add_theme_font_size_override("font_size", 12)
			nl.modulate = Color(0.75, 0.88, 1.0)
			nl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			vb.add_child(nl)

		_appeals_list.add_child(card)
