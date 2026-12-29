extends Node2D
class_name VaultRoom

## Phase 2 VaultRoom: 1x/2x/3x merged rooms, animated pixel interiors, Lv 1..3 overlays,
## real-time production & collect icons, power blackout, Rush risk, and Fire crisis FX.

const PIXEL_SCALE: float = 3.0
const CELL_WIDTH: float = 240.0
const ELEVATOR_WIDTH: float = 120.0
const FLOOR_HEIGHT: float = 168.0

const STAT_LABELS: Dictionary = {
	"S": "GÜÇ",
	"P": "ALGI",
	"A": "ÇEVİKLİK",
	"E": "DAYANIKLILIK",
	"L": "ŞANS",
}

var room_id: String = ""
var room_def: Dictionary = {}
var floor_idx: int = 0
var start_col: int = 0
var width_cells: int = 1
var level: int = 1
var invested_caps: int = 0
var is_selected: bool = false

# Phase 2 runtime state
var is_powered: bool = true
var prod_progress: float = 0.0
var ready_to_collect: bool = false
var rush_heat: float = 0.0
var fire_active: bool = false
var fire_hp: float = 0.0

var _drag_highlight_mode: int = 0  # 0=none, 1=green(open), 2=amber(swap)
var _drag_highlight_text: String = ""

var _anim_sprites: Array[Sprite2D] = []
var _lights: Array[PointLight2D] = []
var _fire_sprites: Array[Sprite2D] = []
var _fire_light: PointLight2D = null
var _anim_timer: float = 0.0
var _anim_frame: int = 0
var _fire_timer: float = 0.0
var _fire_frame: int = 0
var _frame_count: int = 1
var _light_phase: float = 0.0

var _tex_lv2: Texture2D
var _tex_lv3: Texture2D
var _tex_light_cone: Texture2D
var _tex_light_radial: Texture2D
var _tex_fire: Texture2D
var _tex_collect_badge: Texture2D
var _tex_res_icon: Texture2D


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
	_tex_light_radial = load("res://assets/sprites/light_radial.png")
	_tex_fire = load("res://assets/sprites/fx_fire_sheet.png")
	_tex_collect_badge = load("res://assets/sprites/ui_collect_badge.png")

	var prod: Variant = room_def.get("production", null)
	if prod is Dictionary:
		var rk: String = str(prod.get("resource", ""))
		if rk == "energy":
			_tex_res_icon = load("res://assets/sprites/icon_energy.png")
		elif rk == "water":
			_tex_res_icon = load("res://assets/sprites/icon_water.png")
		elif rk == "food":
			_tex_res_icon = load("res://assets/sprites/icon_food.png")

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


func get_max_dwellers() -> int:
	if room_id == "elevator":
		return 0
	return width_cells * int(room_def.get("max_dwellers_per_cell", 2))


func is_production_room() -> bool:
	return room_def.get("production", null) is Dictionary


func is_on_fire() -> bool:
	return fire_active


func get_affinity_stat_key() -> String:
	var raw: String = str(room_def.get("stat_affinity", "E"))
	if raw == "C" or raw == "null" or raw.is_empty():
		return "L"
	return raw


func get_affinity_stat_label() -> String:
	return str(STAT_LABELS.get(get_affinity_stat_key(), "DAYANIKLILIK"))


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


func get_production_amount() -> int:
	var prod: Variant = room_def.get("production", null)
	if not (prod is Dictionary):
		return 0
	var base_amt: float = float(prod.get("base_amount", 16))
	return int(round(base_amt * get_merge_multiplier() * get_level_multiplier()))


func get_rush_risk_percent(luck_sum: int) -> int:
	return clampi(int(round(25.0 + rush_heat - float(luck_sum) * 2.0)), 10, 80)


var _last_cycle_seconds: float = 18.0


func get_remaining_seconds() -> int:
	if not is_production_room() or ready_to_collect:
		return 0
	return maxi(1, int(ceil((1.0 - prod_progress) * _last_cycle_seconds)))


func tick_production(delta: float, stat_sum: int, worker_count: int) -> void:
	if rush_heat > 0.0:
		rush_heat = maxf(0.0, rush_heat - delta * 0.25)

	if not is_production_room() or ready_to_collect or fire_active or not is_powered:
		return
	if worker_count <= 0:
		return

	# Snappy 15-22s production cycle accelerated by workers' matching stat
	var speed_factor: float = 0.72 + float(max(1, stat_sum)) * 0.14
	_last_cycle_seconds = maxf(5.0, 20.0 / speed_factor)
	prod_progress = minf(1.0, prod_progress + delta / _last_cycle_seconds)
	if prod_progress >= 1.0:
		ready_to_collect = true
	queue_redraw()


func collect_production() -> Dictionary:
	var prod: Variant = room_def.get("production", null)
	if not (prod is Dictionary):
		return {}
	ready_to_collect = false
	prod_progress = 0.0
	queue_redraw()
	return {
		"resource": str(prod.get("resource", "")),
		"amount": get_production_amount(),
	}


func start_fire() -> void:
	if fire_active:
		return
	fire_active = true
	fire_hp = 100.0
	_spawn_fire_visuals()
	queue_redraw()


func extinguish_tick(delta: float, fighters: int) -> bool:
	if not fire_active:
		return false
	if fighters > 0:
		fire_hp -= delta * float(fighters) * 18.0
		if fire_hp <= 0.0:
			fire_active = false
			fire_hp = 0.0
			_clear_fire_visuals()
			queue_redraw()
			return true
	queue_redraw()
	return false


func set_powered(powered: bool) -> void:
	if is_powered == powered:
		return
	is_powered = powered
	for l in _lights:
		if is_instance_valid(l):
			l.visible = is_powered
	queue_redraw()


func set_drag_highlight(mode: int, text: String) -> void:
	_drag_highlight_mode = mode
	_drag_highlight_text = text
	queue_redraw()


func get_stat_summary() -> String:
	var mult: float = get_merge_multiplier() * get_level_multiplier()
	if room_id == "vault_entrance":
		var upgrades: Array = room_def.get("upgrades", [])
		var hp: int = int(upgrades[clampi(level - 1, 0, upgrades.size() - 1)].get("door_hp", 500))
		return "Kapı: %d HP  •  Temel Kapasite: 6 Sakin" % hp
	if room_id == "elevator":
		return "Katlar Arası Erişim  •  Kat %d" % (floor_idx + 1)
	var prod: Variant = room_def.get("production", null)
	if prod is Dictionary:
		var amount: int = get_production_amount()
		var res_key: String = str(prod.get("resource", ""))
		var res_label: String = {"energy": "Enerji", "water": "Su", "food": "Yemek"}.get(res_key, res_key)
		var state_tag: String = "  •  [YANGIN!]" if fire_active else ("" if is_powered else "  •  [ENERJİ YOK]")
		return "Üretim: +%d %s (%s)  •  Depo: +%d%s" % [amount, res_label, get_affinity_stat_label(), get_storage_bonus(res_key), state_tag]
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
	_fire_sprites.clear()
	_fire_light = null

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

		var light := PointLight2D.new()
		light.texture = _tex_light_cone
		light.color = light_col
		light.energy = 0.85 if room_id == "vault_entrance" else 0.45
		light.position = Vector2(get_pixel_width() * 0.5, 86.0)
		light.texture_scale = 2.6 if room_id == "vault_entrance" else 1.25
		light.visible = is_powered
		add_child(light)
		_lights.append(light)

		if room_id == "vault_entrance":
			var term_light := PointLight2D.new()
			term_light.texture = _tex_light_radial
			term_light.color = Color(0.38, 0.72, 0.45, 1.0)
			term_light.energy = 0.65
			term_light.position = Vector2(394.0, 96.0)
			term_light.texture_scale = 1.15
			term_light.visible = is_powered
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
			light.visible = is_powered
			add_child(light)
			_lights.append(light)

	if fire_active:
		_spawn_fire_visuals()
	queue_redraw()


func _spawn_fire_visuals() -> void:
	_clear_fire_visuals()
	var count: int = max(1, width_cells)
	for i in range(count):
		var fs := Sprite2D.new()
		fs.texture = _tex_fire
		fs.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		fs.hframes = 4
		fs.vframes = 1
		fs.scale = Vector2(PIXEL_SCALE, PIXEL_SCALE)
		fs.position = Vector2(float(i) * CELL_WIDTH + CELL_WIDTH * 0.5, FLOOR_HEIGHT - 64.0)
		fs.z_index = 12
		add_child(fs)
		_fire_sprites.append(fs)

	_fire_light = PointLight2D.new()
	_fire_light.texture = _tex_light_radial
	_fire_light.color = Color(1.0, 0.42, 0.16, 1.0)
	_fire_light.energy = 1.25
	_fire_light.position = Vector2(get_pixel_width() * 0.5, FLOOR_HEIGHT * 0.55)
	_fire_light.texture_scale = 2.2 + float(width_cells) * 0.6
	add_child(_fire_light)


func _clear_fire_visuals() -> void:
	for fs in _fire_sprites:
		if is_instance_valid(fs):
			fs.queue_free()
	_fire_sprites.clear()
	if _fire_light != null and is_instance_valid(_fire_light):
		_fire_light.queue_free()
	_fire_light = null


func _process(delta: float) -> void:
	_light_phase += delta

	if _frame_count > 1 and not _anim_sprites.is_empty() and is_powered:
		_anim_timer += delta
		var speed: float = 0.24 if room_id == "power_generator" else 0.34
		if _anim_timer >= speed:
			_anim_timer = 0.0
			_anim_frame = (_anim_frame + 1) % _frame_count
			for spr in _anim_sprites:
				spr.frame = _anim_frame

	if not _lights.is_empty() and is_powered:
		var pulse: float = sin(_light_phase * 2.4) * 0.04 + sin(_light_phase * 9.3) * 0.015
		_lights[0].energy = maxf(0.35, (0.75 if room_id != "elevator" else 0.45) + pulse)

	if fire_active:
		_fire_timer += delta
		if _fire_timer >= 0.12:
			_fire_timer = 0.0
			_fire_frame = (_fire_frame + 1) % 4
			for i in range(_fire_sprites.size()):
				_fire_sprites[i].frame = (_fire_frame + i) % 4
		if _fire_light != null:
			_fire_light.energy = 1.15 + sin(_light_phase * 14.0) * 0.25

	if ready_to_collect:
		queue_redraw()


func _draw() -> void:
	var w: float = get_pixel_width()
	var h: float = FLOOR_HEIGHT
	var font: Font = ThemeDB.fallback_font

	# Outer structural walls ONLY on perimeter
	if room_id != "vault_entrance" and room_id != "elevator":
		draw_rect(Rect2(0, 0, 9, h), Color(0.149, 0.176, 0.220, 1.0))
		draw_rect(Rect2(w - 9, 0, 9, h), Color(0.149, 0.176, 0.220, 1.0))
		draw_rect(Rect2(0, 0, 3, h), Color(0.047, 0.055, 0.071, 1.0))
		draw_rect(Rect2(w - 3, 0, 3, h), Color(0.047, 0.055, 0.071, 1.0))
		draw_rect(Rect2(9, 21, 9, h - 51), Color(0.04, 0.05, 0.06, 0.45))
		draw_rect(Rect2(w - 18, 21, 9, h - 51), Color(0.04, 0.05, 0.06, 0.45))

	# Unpowered blackout veil
	if not is_powered:
		draw_rect(Rect2(4, 4, w - 8, h - 8), Color(0.02, 0.02, 0.04, 0.56), true)
		draw_string(font, Vector2(0, h * 0.5), "ENERJİ YOK", HORIZONTAL_ALIGNMENT_CENTER, w, 13, Color(0.85, 0.36, 0.32, 0.92))

	# Level badge pips
	if level > 1:
		for p in range(level):
			draw_rect(Rect2(w - 16 - p * 10, 6, 6, 6), Color(0.949, 0.714, 0.427, 0.95))

	# Subtle production progress bar along floor edge
	if is_production_room() and prod_progress > 0.0 and not ready_to_collect and not fire_active:
		var bar_w: float = w - 24.0
		draw_rect(Rect2(12, h - 14, bar_w, 6), Color(0.05, 0.07, 0.09, 0.85), true)
		draw_rect(Rect2(13, h - 13, (bar_w - 2.0) * clampf(prod_progress, 0.0, 1.0), 4), Color(0.38, 0.68, 0.44, 0.95), true)

	# Glowing bobbing collect icon when production is ready!
	if ready_to_collect and _tex_collect_badge != null:
		var bob_y: float = sin(_light_phase * 5.2) * 6.0
		var pulse_a: float = 0.55 + 0.45 * sin(_light_phase * 6.5)
		var center := Vector2(w * 0.5, h * 0.36 + bob_y)
		var bsz: float = 60.0
		draw_rect(Rect2(center.x - bsz * 0.5 - 4.0, center.y - bsz * 0.5 - 4.0, bsz + 8.0, bsz + 8.0), Color(0.32, 0.88, 0.47, 0.35 * pulse_a), true)
		draw_texture_rect(_tex_collect_badge, Rect2(center.x - bsz * 0.5, center.y - bsz * 0.5, bsz, bsz), false)
		draw_rect(Rect2(center.x - bsz * 0.5 - 2.0, center.y - bsz * 0.5 - 2.0, bsz + 4.0, bsz + 4.0), Color(0.38, 0.94, 0.52, 0.95 * pulse_a), false, 2.5)
		if _tex_res_icon != null:
			var isz: float = 36.0
			draw_texture_rect(_tex_res_icon, Rect2(center.x - isz * 0.5, center.y - isz * 0.5, isz, isz), false)

	# Fire crisis border & extinguish progress bar
	if fire_active:
		draw_rect(Rect2(3, 3, w - 6, h - 6), Color(0.92, 0.32, 0.20, 0.9), false, 3.0)
		var bar_w: float = w - 40.0
		draw_rect(Rect2(20, 14, bar_w, 8), Color(0.08, 0.04, 0.04, 0.9), true)
		draw_rect(Rect2(21, 15, (bar_w - 2.0) * clampf(fire_hp / 100.0, 0.0, 1.0), 6), Color(0.94, 0.36, 0.18, 1.0), true)

	# Drag-and-drop highlight overlay (green = open slot, amber = swap/full)
	if _drag_highlight_mode > 0:
		var col: Color = Color(0.369, 0.639, 0.408, 0.95) if _drag_highlight_mode == 1 else Color(0.84, 0.60, 0.24, 0.95)
		draw_rect(Rect2(3, 3, w - 6, h - 6), Color(col.r, col.g, col.b, 0.18), true)
		draw_rect(Rect2(3, 3, w - 6, h - 6), col, false, 3.0)
		if not _drag_highlight_text.is_empty():
			var pill := Rect2(w * 0.5 - 56.0, 16.0, 112.0, 24.0)
			draw_rect(pill, Color(0.06, 0.08, 0.10, 0.92), true)
			draw_rect(pill, col, false, 2.0)
			draw_string(font, Vector2(pill.position.x, pill.position.y + 16.0), _drag_highlight_text, HORIZONTAL_ALIGNMENT_CENTER, pill.size.x, 12, Color(0.94, 0.94, 0.90, 1.0))

	# Crisp selection highlight border
	if is_selected:
		draw_rect(Rect2(2, 2, w - 4, h - 4), Color(0.949, 0.714, 0.427, 0.95), false, 3.0)
		draw_rect(Rect2(5, 5, w - 10, h - 10), Color(0.949, 0.714, 0.427, 0.12), true)
