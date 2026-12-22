extends Interactable
class_name CarvePoint
## A one-or-more use carve point (for example a severed tail). The hunter
## channels a carve and take_carve() returns the material ids.

var table: Array = []
var remaining := 1
var display_name := "severed tail"


func _ready() -> void:
	super._ready()
	kind = "carve"
	interact_radius = 2.8
	_refresh()


func _refresh() -> void:
	enabled = remaining > 0
	prompt_text = "Carve the %s (%d left)" % [display_name, remaining]
	if remaining <= 0:
		remove_from_group("interactable")


func can_interact(player) -> bool:
	return enabled and remaining > 0 and player != null and player.can_carve()


func get_prompt(player) -> String:
	_refresh()
	return prompt_text


func interact(player) -> void:
	if can_interact(player):
		player.begin_carve(self)


func take_carve() -> Array:
	if remaining <= 0:
		return []
	remaining -= 1
	_refresh()
	return table.duplicate()
