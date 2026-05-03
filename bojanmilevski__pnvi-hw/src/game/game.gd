extends Node

@export var collectible_scene: PackedScene
@export var timer: Timer
@export var timer_label: Label
@export var score_label: Label
@export var panel: Panel

const SPAWN_AREA_SIZE = Vector3(175, 0, 175)
const NUMBER_OF_COLLECTIBLES = 10

var remaining_time = 90
var running = true
var score = 0

func _ready():
	timer_label = get_node("/root/game/ui/timer_panel/timer")
	score_label = get_node("/root/game/ui/score_panel/score")
	panel = get_node("/root/game/ui/panel")
	panel.hide()
	timer_label.text = get_remaining_time()
	score_label.text = get_score()
	spawn_collectibles()
	timer.start()
	
func get_remaining_time():
	var min = remaining_time / 60
	var sec = remaining_time % 60
	return "TIMER: %02d:%02d" % [min, sec]
	
func get_score():
	return "SCORE: %02d / %02d" % [score, NUMBER_OF_COLLECTIBLES]
	
func spawn_collectibles():
	for i in range(NUMBER_OF_COLLECTIBLES):
		var spawn_position = Vector3(
			randf_range(-SPAWN_AREA_SIZE.x / 2, SPAWN_AREA_SIZE.x / 2),
			0,
			randf_range(-SPAWN_AREA_SIZE.z / 2, SPAWN_AREA_SIZE.z / 2)
		)

		var collectible = collectible_scene.instantiate()
		add_child(collectible)
		collectible.global_position = spawn_position
		collectible.connect('collected', _on_collected)
		
func _on_collected():
	if not running:
		return
		
	score += 1
	score_label.text = get_score()
	
	if score >= NUMBER_OF_COLLECTIBLES:
		game_over(true)
		
func game_over(win):
	running = false
	panel.show()
	var message = "All collectibles found! You win!" if win else "Timer ran out! You didn't find all the collectibles! You lose!"
	panel.get_node("label").text += "\n" + message + "\nPress R to restart!"

func _on_timer_timeout() -> void:
	if not running:
		return
		
	remaining_time -= 1
	timer_label.text = get_remaining_time()
	
	if remaining_time <= 0:
		game_over(false)
		
func _input(event):
	if event.is_action_pressed("restart"):
		get_tree().reload_current_scene()
