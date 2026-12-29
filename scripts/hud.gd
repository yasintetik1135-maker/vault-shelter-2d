extends CanvasLayer

## Safe-area aware landscape HUD for Vault Shelter 2D (Phase 0).
## Displays Energy, Water, Food, Caps/Scrap, Dwellers, and live FPS counter.

@onready var _safe_margin: MarginContainer = $SafeAreaMargin
@onready var _energy_bar: ProgressBar = %EnergyBar
@onready var _energy_label: Label = %EnergyValue
@onready var _water_bar: ProgressBar = %WaterBar
@onready var _water_label: Label = %WaterValue
@onready var _food_bar: ProgressBar = %FoodBar
@onready var _food_label: Label = %FoodValue
@onready var _caps_label: Label = %CapsValue
@onready var _dwellers_label: Label = %DwellersValue
@onready var _fps_label: Label = %FpsValue

var _fps_timer: float = 0.0

const BASE_MARGIN_H: int = 16
const BASE_MARGIN_V: int = 10


func _ready() -> void:
	_apply_safe_area_margins()
	get_viewport().size_changed.connect(_apply_safe_area_margins)
	update_resources(86, 100, 78, 100, 82, 100, 500, 3, 12)
	_refresh_fps()


func _process(delta: float) -> void:
	_fps_timer += delta
	if _fps_timer >= 0.25:
		_fps_timer = 0.0
		_refresh_fps()


func update_resources(
	energy: int, energy_max: int,
	water: int, water_max: int,
	food: int, food_max: int,
	caps: int,
	dwellers: int, dwellers_max: int
) -> void:
	_energy_bar.max_value = max(1, energy_max)
	_energy_bar.value = clamp(energy, 0, energy_max)
	_energy_label.text = "%d/%d" % [energy, energy_max]

	_water_bar.max_value = max(1, water_max)
	_water_bar.value = clamp(water, 0, water_max)
	_water_label.text = "%d/%d" % [water, water_max]

	_food_bar.max_value = max(1, food_max)
	_food_bar.value = clamp(food, 0, food_max)
	_food_label.text = "%d/%d" % [food, food_max]

	_caps_label.text = str(caps)
	_dwellers_label.text = "%d/%d" % [dwellers, dwellers_max]


func _refresh_fps() -> void:
	var fps: int = int(Engine.get_frames_per_second())
	_fps_label.text = "%d FPS" % fps
	if fps >= 55:
		_fps_label.add_theme_color_override("font_color", Color(0.45, 0.95, 0.55, 1.0))
	elif fps >= 35:
		_fps_label.add_theme_color_override("font_color", Color(0.98, 0.80, 0.28, 1.0))
	else:
		_fps_label.add_theme_color_override("font_color", Color(0.98, 0.36, 0.36, 1.0))


func _apply_safe_area_margins() -> void:
	if _safe_margin == null:
		return

	var window_size: Vector2i = DisplayServer.window_get_size()
	var safe_rect: Rect2i = DisplayServer.get_display_safe_area()
	var vp_size: Vector2 = get_viewport().get_visible_rect().size

	var margin_left: int = BASE_MARGIN_H
	var margin_right: int = BASE_MARGIN_H
	var margin_top: int = BASE_MARGIN_V
	var margin_bottom: int = BASE_MARGIN_V

	if window_size.x > 0 and window_size.y > 0 and safe_rect.size.x > 0 and safe_rect.size.y > 0:
		var scale_x: float = vp_size.x / float(window_size.x)
		var scale_y: float = vp_size.y / float(window_size.y)

		var inset_left: int = int(round(maxf(0.0, float(safe_rect.position.x)) * scale_x))
		var inset_top: int = int(round(maxf(0.0, float(safe_rect.position.y)) * scale_y))
		var inset_right: int = int(round(maxf(0.0, float(window_size.x - safe_rect.end.x)) * scale_x))
		var inset_bottom: int = int(round(maxf(0.0, float(window_size.y - safe_rect.end.y)) * scale_y))

		margin_left = BASE_MARGIN_H + inset_left
		margin_right = BASE_MARGIN_H + inset_right
		margin_top = BASE_MARGIN_V + inset_top
		margin_bottom = BASE_MARGIN_V + inset_bottom

	_safe_margin.add_theme_constant_override("margin_left", margin_left)
	_safe_margin.add_theme_constant_override("margin_right", margin_right)
	_safe_margin.add_theme_constant_override("margin_top", margin_top)
	_safe_margin.add_theme_constant_override("margin_bottom", margin_bottom)
