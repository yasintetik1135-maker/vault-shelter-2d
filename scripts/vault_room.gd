extends Node2D
class_name VaultRoom

## Represents a built vault room (1x, 2x, or 3x merged) with animated pixel sprites,
## level 1..3 visual upgrade overlays, and warm/themed downward PointLight2D cones.

const PIXEL_SCALE: float = 3.0
const CELL_WIDTH: float = 240.0
const ELEVATOR_WIDTH: float = 120.0
const FLOOR_HEIGHT: float = 168.0

var room_id: String = ""
var room_def: Dictionary = {}
var floor_idx: int = 0
var start_col: int = 0
var width_cells: int = 1
var level: int = 1
var invested_caps: int = 0
var is_selected: bool = false

var _anim_sprites: Array[Sprite2D] = []
var _lights: Array[PointLight2D] = []
var _anim_timer: float = 0.0
var _anim_frame: int = 0
var _frame_count: int = 1
var _light_phase: float = 0.0

var _tex_lv2: Texture2D
var _tex_lv3: Texture2D
var _tex_light_cone: Texture2D


func setup(p_id: String, p_def: Dictionary, p_floor: int, p_start_col: int, p_width: int, p_level: int, p_invested: int) -> void:
	room_id = p_id
	room_def = p_def
	floor_idx = p_floor
	start_col = p_start_col
	width_cells = p_width
	level = p_level
	invested_caps = p_invested
	_light_phase = randf() * TAU

	_tex_lv2 = load("res://assets/sprites/overlay_upgrade_lv2.png")
	_tex_lv3 = load("res://assets/sprites/overlay_upgrade_lv3.png")
	_tex_light_cone = load("res://assets/sprites/light_cone.png")

	rebuild_visuals()


func get_pixel_width() -> float:
	if room_id == "elevator":
		return ELEVATOR_WIDTH
	return CELL_WIDTH * float(width_cells)


func get_world_rect() -> Rect2:
	return Rect2(position, Vector2(get_pixel_width(), FLOOR_HEIGHT))


func get_walkable_bounds() -> Dictionary:
	var pad: float = 28.0
	if room_id == "vault_entrance":
		return {
			"min_x": position.x + 195.0,
			"max_x": position.x + get_pixel_width() - 36.0,
			"floor_y": position.y + FLOOR_HEIGHT - 28.0,
		}
	return {
		"min_x": position.x + pad,
		"max_x": position.x + get_pixel_width() - pad,
		"floor_y": position.y + FLOOR_HEIGHT - 28.0,
	}


func get_max_level() -> int:
	var upgrades: Array = room_def.get("upgrades", [])
	return max(1, upgrades.size())


func get_upgrade_cost() -> int:
	var upgrades: Array = room_def.get("upgrades", [])
	if level >= upgrades.size():
		return -1
	var next_tier: Dictionary = upgrades[level]
	var base_cost: int = int(next_tier.get("cost_caps", 250))
	return int(round(float(base_cost) * (1.0 + 0.75 * float(width_cells - 1))))


func get_refund_caps() -> int:
	return int(floor(float(invested_caps) * 0.5))


func get_merge_multiplier() -> float:
	if width_cells == 2:
		return 2.30
	if width_cells >= 3:
		return 3.75
	return 1.0


func get_level_multiplier() -> float:
	var upgrades: Array = room_def.get("upgrades", [])
	if level - 1 >= 0 and level - 1 < upgrades.size():
		return float(upgrades[level - 1].get("output_multiplier", 1.0))
	return 1.0


func get_stat_summary() -> String:
	var mult: float = get_merge_multiplier() * get_level_multiplier()
	if room_id == "vault_entrance":
		var upgrades: Array = room_def.get("upgrades", [])
		var hp: int = int(upgrades[clampi(level - 1, 0, upgrades.size() - 1)].get("door_hp", 500))
		return "Kapı Dayanıklılığı: %d HP  •  Temel Kapasite: 6 Sakin" % hp
	if room_id == "elevator":
		return "Katlar Arası Erişim  •  Kat %d" % (floor_idx + 1)
	var prod: Variant = room_def.get("production", null)
	if prod is Dictionary:
		var amount: int = int(round(float(prod.get("base_amount", 10)) * mult))
		var res_key: String = str(prod.get("resource", ""))
		var res_label: String = {"energy": "Enerji", "water": "Su", "food": "Yemek"}.get(res_key, res_key)
		return "Üretim: +%d %s/dk  •  Depo: +%d" % [amount, res_label, get_storage_bonus(res_key)]
	if room_id == "living_quarters":
		return "Sakin Kapasitesi: +%d Kişi" % get_storage_bonus("population_cap")
	if room_id == "storage":
		return "Eşya/Erzak Deposu: +%d Slot" % get_storage_bonus("item_storage")
	return str(room_def.get("short_desc", ""))


func get_storage_bonus(key: String) -> int:
	var bonus: Dictionary = room_def.get("storage_bonus", {})
	if not bonus.has(key):
		return 0
	var base_val: float = float(bonus[key])
	if room_id == "vault_entrance":
		return int(base_val)
	return int(round(base_val * get_merge_multiplier() * get_level_multiplier()))


func set_selected(selected: bool) -> void:
	is_selected = selected
	queue_redraw()


func rebuild_visuals() -> void:
	for child in get_children():
		child.queue_free()
	_anim_sprites.clear()
	_lights.clear()

	var art: Dictionary = room_def.get("art", {})
	var tex_path: String = str(art.get("sprite", ""))
	var tex: Texture2D = load(tex_path)
	_frame_count = int(art.get("frames", 1))
	var light_col: Color = Color.html(str(room_def.get("light_color", "#f2b66d")))

	if room_id == "vault_entrance" or room_id == "elevator":
		var spr := Sprite2D.new()
		spr.texture = tex
		spr.centered = false
		spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		spr.scale = Vector2(PIXEL_SCALE, PIXEL_SCALE)
		add_child(spr)

		# Atmospheric ceiling light cone
		var light := PointLight2D.new()
		light.texture = _tex_light_cone
		light.color = light_col
		light.energy = 0.85 if room_id == "vault_entrance" else 0.45
		light.position = Vector2(get_pixel_width() * 0.5, 86.0)
		light.texture_scale = 2.6 if room_id == "vault_entrance" else 1.25
		add_child(light)
		_lights.append(light)

		# Secondary cool terminal light for Vault Entrance
		if room_id == "vault_entrance":
			var term_light := PointLight2D.new()
			term_light.texture = load("res://assets/sprites/light_radial.png")
			term_light.color = Color(0.38, 0.72, 0.45, 1.0)
			term_light.energy = 0.65
			term_light.position = Vector2(394.0, 96.0)
			term_light.texture_scale = 1.15
			add_child(term_light)
			_lights.append(term_light)
	else:
		for i in range(width_cells):
			var cell_x: float = float(i) * CELL_WIDTH
			var spr := Sprite2D.new()
			spr.texture = tex
			spr.centered = false
			spr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			spr.hframes = _frame_count
			spr.vframes = 1
			spr.frame = _anim_frame % _frame_count
			spr.position = Vector2(cell_x, 0.0)
			spr.scale = Vector2(PIXEL_SCALE, PIXEL_SCALE)
			add_child(spr)
			_anim_sprites.append(spr)

			if level >= 2 and _tex_lv2 != null:
				var ov2 := Sprite2D.new()
				ov2.texture = _tex_lv2
				ov2.centered = false
				ov2.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				ov2.position = Vector2(cell_x, 0.0)
				ov2.scale = Vector2(PIXEL_SCALE, PIXEL_SCALE)
				add_child(ov2)

			if level >= 3 and _tex_lv3 != null:
				var ov3 := Sprite2D.new()
				ov3.texture = _tex_lv3
				ov3.centered = false
				ov3.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
				ov3.position = Vector2(cell_x, 0.0)
				ov3.scale = Vector2(PIXEL_SCALE, PIXEL_SCALE)
				add_child(ov3)

			var light := PointLight2D.new()
			light.texture = _tex_light_cone
			light.color = light_col
			light.energy = 0.72 + float(level - 1) * 0.14
			light.position = Vector2(cell_x + CELL_WIDTH * 0.5, 92.0)
			light.texture_scale = 2.05
			add_child(light)
			_lights.append(light)

	queue_redraw()


func _process(delta: float) -> void:
	_light_phase += delta
	if _frame_count > 1 and not _anim_sprites.is_empty():
		_anim_timer += delta
		var speed: float = 0.24 if room_id == "power_generator" else 0.34
		if _anim_timer >= speed:
			_anim_timer = 0.0
			_anim_frame = (_anim_frame + 1) % _frame_count
			for spr in _anim_sprites:
				spr.frame = _anim_frame

	# Subtle moody tungsten lamp flicker
	if not _lights.is_empty():
		var pulse: float = sin(_light_phase * 2.4) * 0.04 + sin(_light_phase * 9.3) * 0.015
		_lights[0].energy = maxf(0.35, (0.75 if room_id != "elevator" else 0.45) + pulse)


func _draw() -> void:
	var w: float = get_pixel_width()
	var h: float = FLOOR_HEIGHT

	# Seamless outer structural walls ONLY on the room perimeter (merged cells share interior)
	if room_id != "vault_entrance" and room_id != "elevator":
		draw_rect(Rect2(0, 0, 9, h), Color(0.149, 0.176, 0.220, 1.0))
		draw_rect(Rect2(w - 9, 0, 9, h), Color(0.149, 0.176, 0.220, 1.0))
		draw_rect(Rect2(0, 0, 3, h), Color(0.047, 0.055, 0.071, 1.0))
		draw_rect(Rect2(w - 3, 0, 3, h), Color(0.047, 0.055, 0.071, 1.0))
		# 2.5D inner side shadow gradients
		draw_rect(Rect2(9, 21, 9, h - 51), Color(0.04, 0.05, 0.06, 0.45))
		draw_rect(Rect2(w - 18, 21, 9, h - 51), Color(0.04, 0.05, 0.06, 0.45))

	# Level badge pips in top-right corner when upgraded
	if level > 1:
		for p in range(level):
			draw_rect(Rect2(w - 16 - p * 10, 6, 6, 6), Color(0.949, 0.714, 0.427, 0.95))

	# Crisp selection highlight border
	if is_selected:
		draw_rect(Rect2(2, 2, w - 4, h - 4), Color(0.949, 0.714, 0.427, 0.95), false, 3.0)
		draw_rect(Rect2(5, 5, w - 10, h - 10), Color(0.949, 0.714, 0.427, 0.14), true)
