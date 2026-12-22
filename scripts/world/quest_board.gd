extends Interactable
class_name QuestBoard
## Brindlewatch quest board. Main connects open_requested to the quest UI.

signal open_requested


func _ready() -> void:
	super._ready()
	kind = "quest_board"
	prompt_text = "Read the quest board"
	interact_radius = 3.4


func interact(_player) -> void:
	open_requested.emit()
