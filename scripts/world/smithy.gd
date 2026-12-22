extends Interactable
class_name Smithy
## Brindlewatch smithy. Main connects open_requested to the smithy UI.

signal open_requested


func _ready() -> void:
	super._ready()
	kind = "smithy"
	prompt_text = "Use the smithy"
	interact_radius = 3.4


func interact(_player) -> void:
	open_requested.emit()
