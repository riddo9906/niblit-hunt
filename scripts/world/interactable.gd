extends Node3D
class_name Interactable
## Base class for anything the hunter can use with Interact. The player finds
## the nearest enabled node in group "interactable" and calls interact(self).

var prompt_text := "Interact"
var interact_radius := 3.0
var kind := "generic"
var enabled := true
signal interacted(player)


func _ready() -> void:
	add_to_group("interactable")


func can_interact(_player) -> bool:
	return enabled


func get_prompt(_player) -> String:
	return prompt_text


func interact(player) -> void:
	if can_interact(player):
		interacted.emit(player)
