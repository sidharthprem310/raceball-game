class_name BoostPad
extends Area3D
## Collectible stadium boost pad that refills the car's boost meter and respawns.

@export var boost_amount: float = 100.0
@export var is_big_pad: bool = true
@export var respawn_time: float = 10.0

var _available: bool = true
var _respawn_timer: float = 0.0
var _base_y: float = 0.0

@onready var orb_mesh: MeshInstance3D = $OrbMesh
@onready var pad_ring: MeshInstance3D = $PadRing


func _ready() -> void:
	collision_layer = 8 # Layer 4: BoostPad
	collision_mask = 2  # Layer 2: Car
	monitoring = true
	body_entered.connect(_on_body_entered)
	if orb_mesh != null:
		_base_y = orb_mesh.position.y


func _process(delta: float) -> void:
	if not _available:
		_respawn_timer -= delta
		if _respawn_timer <= 0.0:
			_set_available(true)
		return

	if orb_mesh != null:
		orb_mesh.rotation.y += delta * (2.6 if is_big_pad else 1.8)
		orb_mesh.position.y = _base_y + sin(Time.get_ticks_msec() * 0.004) * 0.14


func reset_pad() -> void:
	_set_available(true)


func _set_available(available: bool) -> void:
	_available = available
	_respawn_timer = 0.0 if available else respawn_time
	if orb_mesh != null:
		orb_mesh.visible = available
	if pad_ring != null:
		pad_ring.visible = true
		var mat := pad_ring.material_override as StandardMaterial3D
		if mat != null:
			mat.emission_energy_multiplier = 2.0 if available else 0.15


func _on_body_entered(body: Node3D) -> void:
	if not _available:
		return
	if body.has_method("add_boost"):
		var added: bool = body.add_boost(boost_amount)
		if added:
			_set_available(false)
