extends Interactable
class_name VaultPoint
## A low obstacle the hunter can vault over. Local -Z is the far side of the
## obstacle; the hunter always lands on the side opposite the approach.

var landing_offset := 2.4
var vault_height := 1.55
var stamina_cost := 8.0


func _ready() -> void:
	super._ready()
	kind = "vault"
	prompt_text = "Vault the fallen log"
	interact_radius = 2.9


func can_interact(player) -> bool:
	return enabled and player != null and player.can_vault()


func interact(player) -> void:
	if can_interact(player):
		player.start_vault(self)


func get_landing_for(from_pos: Vector3) -> Vector3:
	var local := to_local(from_pos)
	var side := -1.0 if local.z >= 0.0 else 1.0
	return global_transform * Vector3(local.x * 0.25, 0.0, side * landing_offset)
