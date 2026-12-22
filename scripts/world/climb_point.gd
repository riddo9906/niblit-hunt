extends Interactable
class_name ClimbPoint
## A marked ladder/vine wall. The hunter climbs at this node's position and
## mantles onto top_point when reaching the top.

var top_point := Vector3.ZERO
var climb_height := 3.2
var face_yaw := 0.0


func _ready() -> void:
	super._ready()
	kind = "climb"
	prompt_text = "Climb the scout ladder"
	interact_radius = 2.2


func can_interact(player) -> bool:
	return enabled and player != null and player.can_climb()


func interact(player) -> void:
	if can_interact(player):
		player.start_climb(self)
