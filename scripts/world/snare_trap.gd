extends Node3D
## A spring snare placed by the hunter. It arms after 0.5 s and catches a limping
## Brambletusk that walks into its radius. Monster code checks group "snare_trap".

var radius := 2.7
var arm_delay := 0.5
var trap_lifetime := 30.0
var age := 0.0
var armed := false
var triggered := false

var _ring: MeshInstance3D
var _glow: MeshInstance3D


func _ready() -> void:
	add_to_group("snare_trap")
	_ring = MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = radius - 0.16
	torus.outer_radius = radius
	torus.rings = 32
	torus.ring_segments = 6
	_ring.mesh = torus
	_ring.position.y = 0.07
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.62, 0.44, 0.24)
	mat.roughness = 0.85
	_ring.material_override = mat
	add_child(_ring)

	_glow = MeshInstance3D.new()
	var disc := CylinderMesh.new()
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.height = 0.03
	disc.radial_segments = 32
	_glow.mesh = disc
	_glow.position.y = 0.05
	var gmat := StandardMaterial3D.new()
	gmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gmat.albedo_color = Color(0.95, 0.78, 0.30, 0.14)
	_glow.material_override = gmat
	add_child(_glow)


func _process(delta: float) -> void:
	if triggered:
		return
	age += delta
	armed = age >= arm_delay
	if age >= trap_lifetime:
		queue_free()


func is_armed() -> bool:
	return armed and not triggered and not is_queued_for_deletion()


func trigger() -> void:
	if triggered:
		return
	triggered = true
	armed = false
	if _ring != null:
		_ring.scale = Vector3(0.55, 1.0, 0.55)
		_ring.position.y = 0.16
	if _glow != null:
		_glow.visible = false
	# Leave the sprung ring visible for a moment, then clean up.
	get_tree().create_timer(1.2).timeout.connect(queue_free)
