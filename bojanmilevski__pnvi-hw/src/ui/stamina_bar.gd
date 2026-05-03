extends ProgressBar

@export var player: Node

func _ready() -> void:
	player = get_node("/root/game/player")
	update_bar()

func _process(delta: float) -> void:
	update_bar()

func update_bar():
	var percent = player.stamina / player.MAX_STAMINA
	value = percent * 100
