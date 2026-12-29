extends Node2D

## Main Phase 0 cutaway test scene controller.
## Loads JSON game data and drives subtle ambient lighting and elevator animation.

@onready var _door_light: PointLight2D = $VaultWorld/Lighting/DoorWarmLight
@onready var _console_light: PointLight2D = $VaultWorld/Lighting/ConsoleCoolLight
@onready var _elevator_car: Sprite2D = $VaultWorld/ElevatorShaft/ElevatorCar
@onready var _elevator_light: PointLight2D = $VaultWorld/ElevatorShaft/ElevatorCar/ElevatorBeaconLight

var _time: float = 0.0
var _elevator_base_y: float = 112.0
var _rooms_data: Dictionary = {}
var _items_data: Dictionary = {}


func _ready() -> void:
	_rooms_data = _load_json("res://data/rooms.json")
	_items_data = _load_json("res://data/items.json")
	if _elevator_car != null:
		_elevator_base_y = _elevator_car.position.y


func _process(delta: float) -> void:
	_time += delta

	# Subtle warm industrial lamp flicker
	if _door_light != null:
		_door_light.energy = 0.88 + sin(_time * 3.1) * 0.05 + sin(_time * 11.7) * 0.02

	# Cool security terminal pulse
	if _console_light != null:
		_console_light.energy = 0.72 + sin(_time * 2.2) * 0.08

	# Smooth idle elevator car travel between Floor 0 and Floor 2
	if _elevator_car != null:
		var cycle: float = (sin(_time * 0.45 - PI * 0.5) + 1.0) * 0.5
		_elevator_car.position.y = _elevator_base_y + cycle * 480.0

	if _elevator_light != null:
		_elevator_light.energy = 0.55 + absf(sin(_time * 4.0)) * 0.25


func _load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_warning("Missing data file: %s" % path)
		return {}
	var text: String = FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		return parsed
	return {}
