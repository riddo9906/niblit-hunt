extends Interactable
class_name SupplyBox
## Brindlewatch supply box. Main connects open_requested to the supply UI.

signal open_requested


func _ready() -> void:
	super._ready()
	kind = "supply_box"
	prompt_text = "Open the supply box"
	interact_radius = 3.0


func interact(_player) -> void:
	open_requested.emit()
