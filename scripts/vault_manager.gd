extends Node2D
class_name VaultManager

## Core Phase 1 Vault Grid, Building, Excavation, Auto-Merge, Upgrade & Demolish Manager.
## Manages 8 underground floors, 7 columns (3 left + elevator + 3 right), real dwellers, and HUD sync.

signal vault_state_changed(state: Dictionary)
signal room_selected(room: VaultRoom)
signal build_mode_changed(room_id: String)
signal feedback_message(text: String)
signal empty_space_tapped()

const NUM_FLOORS: int = 8
const NUM_COLS: int = 7
const ELEVATOR_COL: int = 3

const CELL_WIDTH: float = 240.0
const ELEVATOR_WIDTH: float = 120.0
const FLOOR_HEIGHT: float = 168.0
const GRID_ORIGIN_Y: float = 480.0
const ELEVATOR_X: float = 580.0

var rooms_defs: Dictionary = {}
var grid_config: Dictionary = {}
var caps: int = 1200

var _grid: Array = []          # [floor][col] -> VaultRoom or null
var _rooms: Array[VaultRoom] = []
var _dwellers: Array[PixelDweller] = []
var _build_counts: Dictionary = {}

var _rooms_container: Node2D
var _dwellers_container: Node2D
var _elevator_car: Sprite2D
var _elevator_light: PointLight2D
var _icon_caps: Texture2D

var _build_room_id: String = ""
var _valid_cells: Array[Vector2i] = []
var _selected_room: VaultRoom = null
var _pulse_time: float = 0.0
var _elevator_anim_time: float = 0.0


func _ready() -> void:
	_icon_caps = load("res://assets/sprites/icon_caps.png")
	_load_rooms_data()
	_init_grid()

	_rooms_container = Node2D.new()
	_rooms_container.name = "Rooms"
	add_child(_rooms_container)

	_dwellers_container = Node2D.new()
	_dwellers_container.name = "Dwellers"
	add_child(_dwellers_container)

	_setup_elevator_car()
	_build_starter_vault()
	_emit_state()


func _process(delta: float) -> void:
	_pulse_time += delta
	if not _build_room_id.is_empty():
		queue_redraw()

	# Smoothly patrol elevator car between top and deepest built elevator shaft
	if _elevator_car != null:
		var max_elev_floor: int = _get_deepest_elevator_floor()
		if max_elev_floor > 0:
			_elevator_anim_time += delta
			var travel_h: float = float(max_elev_floor) * FLOOR_HEIGHT
			var cycle: float = (sin(_elevator_anim_time * 0.55 - PI * 0.5) + 1.0) * 0.5
			_elevator_car.position.y = GRID_ORIGIN_Y + 26.0 + cycle * travel_h
		else:
			_elevator_car.position.y = GRID_ORIGIN_Y + 26.0


func get_buildable_room_defs() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var order: Array[String] = [
		"power_generator",
		"water_treatment",
		"hydroponics",
		"living_quarters",
		"storage",
		"elevator",
	]
	for rid in order:
		if rooms_defs.has(rid):
			result.append(rooms_defs[rid])
	return result


func get_room_build_cost(room_id: String, floor_idx: int) -> Dictionary:
	var def: Dictionary = rooms_defs.get(room_id, {})
	var base: int = int(def.get("base_cost_caps", 100))
	var inc: int = int(def.get("cost_increment_caps", 20))
	var count: int = int(_build_counts.get(room_id, 0))
	var room_cost: int = base + count * inc
	var dig_base: int = int(grid_config.get("dig_base_cost_caps", 25))
	var dig_step: int = int(grid_config.get("dig_depth_step_caps", 10))
	var dig_cost: int = dig_base + floor_idx * dig_step
	return {
		"room_cost": room_cost,
		"dig_cost": dig_cost,
		"total": room_cost + dig_cost,
	}


func set_build_mode(room_id: String) -> void:
	_select_room(null)
	_build_room_id = room_id
	_valid_cells.clear()
	if not _build_room_id.is_empty():
		_valid_cells = _compute_valid_cells(_build_room_id)
	build_mode_changed.emit(_build_room_id)
	queue_redraw()


func cancel_build_mode() -> void:
	if not _build_room_id.is_empty():
		set_build_mode("")


func handle_world_tap(world_pos: Vector2) -> void:
	if not _build_room_id.is_empty():
		for cell in _valid_cells:
			var rect: Rect2 = get_cell_rect(cell.y, cell.x)
			if rect.has_point(world_pos):
				_try_build_at(_build_room_id, cell.y, cell.x)
				return
		# Tapped outside valid cells -> cancel build mode cleanly
		cancel_build_mode()
		return

	# Check if user tapped an existing room
	for room in _rooms:
		if room.get_world_rect().has_point(world_pos):
			_select_room(room)
			return
	_select_room(null)
	empty_space_tapped.emit()


func can_demolish_room(room: VaultRoom) -> Dictionary:
	if room == null:
		return {"ok": false, "reason": ""}
	if not bool(room.room_def.get("destructible", true)):
		return {"ok": false, "reason": "Sığınak Kapısı yıkılamaz."}

	if room.room_id == "elevator":
		if room.floor_idx == 0:
			return {"ok": false, "reason": "1. kat ana asansörü yıkılamaz."}
		if room.floor_idx + 1 < NUM_FLOORS and _grid[room.floor_idx + 1][ELEVATOR_COL] != null:
			return {"ok": false, "reason": "Önce alt kattaki asansörü yıkmalısın."}
		for c in range(NUM_COLS):
			if c != ELEVATOR_COL and _grid[room.floor_idx][c] != null:
				return {"ok": false, "reason": "Bu katta bağlı odalar varken asansör yıkılamaz."}
		return {"ok": true, "reason": ""}

	# Prevent orphaning outer rooms connected through this room
	if room.start_col < ELEVATOR_COL:
		var outer_left: int = room.start_col - 1
		if outer_left >= 0 and _grid[room.floor_idx][outer_left] != null:
			return {"ok": false, "reason": "Dış tarafta bağlı oda varken yıkılamaz."}
	elif room.start_col > ELEVATOR_COL:
		var outer_right: int = room.start_col + room.width_cells
		if outer_right < NUM_COLS and _grid[room.floor_idx][outer_right] != null:
			return {"ok": false, "reason": "Dış tarafta bağlı oda varken yıkılamaz."}

	return {"ok": true, "reason": ""}


func upgrade_selected_room() -> void:
	if _selected_room == null:
		return
	var cost: int = _selected_room.get_upgrade_cost()
	if cost < 0:
		feedback_message.emit("Oda zaten maksimum seviyede (Lv 3).")
		return
	if caps < cost:
		feedback_message.emit("Yetersiz Hurda/Kapak! Gerekli: %d" % cost)
		return

	caps -= cost
	_selected_room.level += 1
	_selected_room.invested_caps += cost
	_selected_room.rebuild_visuals()

	# Check if upgrading now allows merging with adjacent same-type & same-level rooms
	var merged: VaultRoom = _try_auto_merge(_selected_room)
	_select_room(merged)
	_emit_state()
	feedback_message.emit("%s -> Seviye %d yükseltildi!" % [str(merged.room_def.get("name", "")), merged.level])


func demolish_selected_room() -> void:
	if _selected_room == null:
		return
	var room: VaultRoom = _selected_room
	var check: Dictionary = can_demolish_room(room)
	if not bool(check.get("ok", false)):
		feedback_message.emit(str(check.get("reason", "Bu oda yıkılamaz.")))
		return

	var refund: int = room.get_refund_caps()
	caps += refund

	# Safely relocate dwellers in this room back to Vault Entrance
	var entrance: VaultRoom = _find_vault_entrance()
	for d in _dwellers:
		if d.assigned_room == room and entrance != null:
			var b: Dictionary = entrance.get_walkable_bounds()
			d.update_walk_bounds(entrance, float(b["min_x"]), float(b["max_x"]), float(b["floor_y"]))

	_remove_room_from_grid(room)
	_select_room(null)
	_emit_state()
	feedback_message.emit("Oda yıkıldı (+%d Hurda iade)." % refund)


func get_cell_rect(floor_idx: int, col: int) -> Rect2:
	var y: float = GRID_ORIGIN_Y + float(floor_idx) * FLOOR_HEIGHT
	var x: float = _col_to_x(col)
	var w: float = ELEVATOR_WIDTH if col == ELEVATOR_COL else CELL_WIDTH
	return Rect2(x, y, w, FLOOR_HEIGHT)


func _col_to_x(col: int) -> float:
	if col == ELEVATOR_COL:
		return ELEVATOR_X
	if col < ELEVATOR_COL:
		return ELEVATOR_X - float(ELEVATOR_COL - col) * CELL_WIDTH
	return ELEVATOR_X + ELEVATOR_WIDTH + float(col - ELEVATOR_COL - 1) * CELL_WIDTH


func _try_build_at(room_id: String, floor_idx: int, col: int) -> void:
	var cost_info: Dictionary = get_room_build_cost(room_id, floor_idx)
	var total: int = int(cost_info["total"])
	if caps < total:
		feedback_message.emit("Yetersiz Hurda/Kapak! Gerekli: %d" % total)
		return

	caps -= total
	_build_counts[room_id] = int(_build_counts.get(room_id, 0)) + 1

	var room: VaultRoom = _spawn_room(room_id, floor_idx, col, 1, 1, total)
	var final_room: VaultRoom = _try_auto_merge(room)

	# Keep build mode active with updated valid cells if player can afford more, else exit cleanly
	_valid_cells = _compute_valid_cells(_build_room_id)
	if _valid_cells.is_empty():
		cancel_build_mode()
	else:
		queue_redraw()

	_emit_state()
	var rname: String = str(final_room.room_def.get("name", room_id))
	if final_room.width_cells > 1:
		feedback_message.emit("%s kuruldu ve %dx geniş odaya birleşti!" % [rname, final_room.width_cells])
	else:
		feedback_message.emit("%s kuruldu (-%d Hurda)." % [rname, total])


func _try_auto_merge(room: VaultRoom) -> VaultRoom:
	if not bool(room.room_def.get("mergeable", false)):
		return room

	var max_w: int = int(room.room_def.get("max_merge_cells", 3))
	var f: int = room.floor_idx
	var current: VaultRoom = room

	# Try merging left and right (handles 1+1=2, 2+1=3, and 1+1+1=3 bridge merges)
	var merged_any: bool = true
	while merged_any:
		merged_any = false
		var left_col: int = current.start_col - 1
		var right_col: int = current.start_col + current.width_cells

		# Left neighbor (must stay on same side of elevator)
		if left_col >= 0 and left_col != ELEVATOR_COL:
			var left_room: VaultRoom = _grid[f][left_col]
			if _can_merge(left_room, current, max_w):
				current = _merge_two_rooms(left_room, current)
				merged_any = true
				continue

		# Right neighbor
		if right_col < NUM_COLS and right_col != ELEVATOR_COL:
			var right_room: VaultRoom = _grid[f][right_col]
			if _can_merge(current, right_room, max_w):
				current = _merge_two_rooms(current, right_room)
				merged_any = true
				continue

	return current


func _can_merge(a: VaultRoom, b: VaultRoom, max_w: int) -> bool:
	if a == null or b == null or a == b:
		return false
	if a.room_id != b.room_id:
		return false
	if a.level != b.level:
		return false
	return (a.width_cells + b.width_cells) <= max_w


func _merge_two_rooms(left_room: VaultRoom, right_room: VaultRoom) -> VaultRoom:
	var new_start: int = left_room.start_col
	var new_width: int = left_room.width_cells + right_room.width_cells
	var total_invested: int = left_room.invested_caps + right_room.invested_caps
	var f: int = left_room.floor_idx

	# Move dwellers from right_room into left_room
	var affected_dwellers: Array[PixelDweller] = []
	for d in _dwellers:
		if d.assigned_room == left_room or d.assigned_room == right_room:
			affected_dwellers.append(d)

	_remove_room_from_grid(right_room)
	left_room.start_col = new_start
	left_room.width_cells = new_width
	left_room.invested_caps = total_invested
	left_room.position = Vector2(_col_to_x(new_start), GRID_ORIGIN_Y + float(f) * FLOOR_HEIGHT)
	for c in range(new_start, new_start + new_width):
		_grid[f][c] = left_room
	left_room.rebuild_visuals()

	var b: Dictionary = left_room.get_walkable_bounds()
	for d in affected_dwellers:
		d.update_walk_bounds(left_room, float(b["min_x"]), float(b["max_x"]), float(b["floor_y"]))

	return left_room


func _compute_valid_cells(room_id: String) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if room_id == "elevator":
		for f in range(1, NUM_FLOORS):
			if _grid[f][ELEVATOR_COL] == null and _grid[f - 1][ELEVATOR_COL] != null:
				cells.append(Vector2i(ELEVATOR_COL, f))
		return cells

	for f in range(NUM_FLOORS):
		for c in range(NUM_COLS):
			if c == ELEVATOR_COL:
				continue
			# Floor 0 Col 0 is exterior blast door bedrock approach
			if f == 0 and c == 0:
				continue
			if _grid[f][c] != null:
				continue
			var has_left: bool = (c > 0 and _grid[f][c - 1] != null)
			var has_right: bool = (c + 1 < NUM_COLS and _grid[f][c + 1] != null)
			if has_left or has_right:
				cells.append(Vector2i(c, f))
	return cells


func _spawn_room(room_id: String, floor_idx: int, start_col: int, width_cells: int, level: int, invested: int) -> VaultRoom:
	var room := VaultRoom.new()
	room.position = Vector2(_col_to_x(start_col), GRID_ORIGIN_Y + float(floor_idx) * FLOOR_HEIGHT)
	room.setup(room_id, rooms_defs[room_id], floor_idx, start_col, width_cells, level, invested)
	_rooms_container.add_child(room)
	_rooms.append(room)
	for c in range(start_col, start_col + width_cells):
		_grid[floor_idx][c] = room
	return room


func _remove_room_from_grid(room: VaultRoom) -> void:
	for c in range(room.start_col, room.start_col + room.width_cells):
		if c >= 0 and c < NUM_COLS and _grid[room.floor_idx][c] == room:
			_grid[room.floor_idx][c] = null
	_rooms.erase(room)
	room.queue_free()


func _spawn_dweller(p_name: String, variant: int, room: VaultRoom) -> void:
	var dweller := PixelDweller.new()
	var b: Dictionary = room.get_walkable_bounds()
	dweller.setup(p_name, variant, room, float(b["min_x"]), float(b["max_x"]), float(b["floor_y"]))
	_dwellers_container.add_child(dweller)
	_dwellers.append(dweller)


func _build_starter_vault() -> void:
	var entrance: VaultRoom = _spawn_room("vault_entrance", 0, 1, 2, 1, 0)
	_spawn_room("elevator", 0, ELEVATOR_COL, 1, 1, 0)
	_spawn_room("elevator", 1, ELEVATOR_COL, 1, 1, 0)
	var starter_power: VaultRoom = _spawn_room("power_generator", 0, 4, 1, 1, 100)
	_build_counts["power_generator"] = 1

	# 3 real pixel dwellers in the scene (matches HUD count 3/6 exactly!)
	_spawn_dweller("Kaya", 0, entrance)
	_spawn_dweller("Eren", 1, entrance)
	_spawn_dweller("Defne", 2, starter_power)


func _setup_elevator_car() -> void:
	_elevator_car = Sprite2D.new()
	_elevator_car.texture = load("res://assets/sprites/elevator_car.png")
	_elevator_car.centered = false
	_elevator_car.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_elevator_car.scale = Vector2(3.0, 3.0)
	_elevator_car.position = Vector2(ELEVATOR_X + 12.0, GRID_ORIGIN_Y + 26.0)
	_elevator_car.z_index = 5
	add_child(_elevator_car)

	_elevator_light = PointLight2D.new()
	_elevator_light.texture = load("res://assets/sprites/light_radial.png")
	_elevator_light.color = Color(0.95, 0.71, 0.43, 1.0)
	_elevator_light.energy = 0.65
	_elevator_light.position = Vector2(16.0, 14.0)
	_elevator_light.texture_scale = 0.55
	_elevator_car.add_child(_elevator_light)


func _get_deepest_elevator_floor() -> int:
	var deepest: int = 0
	for f in range(NUM_FLOORS):
		if _grid[f][ELEVATOR_COL] != null:
			deepest = f
	return deepest


func _find_vault_entrance() -> VaultRoom:
	for r in _rooms:
		if r.room_id == "vault_entrance":
			return r
	return null


func _select_room(room: VaultRoom) -> void:
	if _selected_room != null and is_instance_valid(_selected_room):
		_selected_room.set_selected(false)
	_selected_room = room
	if _selected_room != null:
		_selected_room.set_selected(true)
	room_selected.emit(_selected_room)


func _emit_state() -> void:
	var energy_cap: int = 40
	var water_cap: int = 40
	var food_cap: int = 40
	var pop_cap: int = 0
	var item_cap: int = 0

	for r in _rooms:
		energy_cap += r.get_storage_bonus("energy")
		water_cap += r.get_storage_bonus("water")
		food_cap += r.get_storage_bonus("food")
		pop_cap += r.get_storage_bonus("population_cap")
		item_cap += r.get_storage_bonus("item_storage")

	vault_state_changed.emit({
		"energy": int(round(float(energy_cap) * 0.85)),
		"energy_max": energy_cap,
		"water": int(round(float(water_cap) * 0.78)),
		"water_max": water_cap,
		"food": int(round(float(food_cap) * 0.82)),
		"food_max": food_cap,
		"caps": caps,
		"dwellers": _dwellers.size(),
		"dwellers_max": max(pop_cap, _dwellers.size()),
		"item_storage": item_cap,
	})


func _init_grid() -> void:
	_grid.clear()
	for f in range(NUM_FLOORS):
		var row: Array = []
		row.resize(NUM_COLS)
		row.fill(null)
		_grid.append(row)


func _load_rooms_data() -> void:
	var path: String = "res://data/rooms.json"
	if not FileAccess.file_exists(path):
		push_error("Missing data/rooms.json")
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		grid_config = parsed.get("grid", {})
		for r in parsed.get("rooms", []):
			if r is Dictionary and r.has("id"):
				rooms_defs[str(r["id"])] = r


func _draw() -> void:
	if _build_room_id.is_empty():
		return

	var pulse: float = 0.55 + 0.35 * sin(_pulse_time * 4.5)
	var fill_col := Color(0.369, 0.639, 0.408, 0.16 * pulse)
	var border_col := Color(0.45, 0.78, 0.48, 0.90)
	var font: Font = ThemeDB.fallback_font

	for cell in _valid_cells:
		var rect: Rect2 = get_cell_rect(cell.y, cell.x)
		var inner := rect.grow(-4.0)
		draw_rect(inner, fill_col, true)
		draw_rect(inner, border_col, false, 3.0)

		# Pixel corner brackets
		var b: float = 14.0
		draw_line(inner.position, inner.position + Vector2(b, 0), Color(0.75, 0.95, 0.76, 1.0), 3.0)
		draw_line(inner.position, inner.position + Vector2(0, b), Color(0.75, 0.95, 0.76, 1.0), 3.0)
		draw_line(inner.end, inner.end - Vector2(b, 0), Color(0.75, 0.95, 0.76, 1.0), 3.0)
		draw_line(inner.end, inner.end - Vector2(0, b), Color(0.75, 0.95, 0.76, 1.0), 3.0)

		var cost_info: Dictionary = get_room_build_cost(_build_room_id, cell.y)
		var total: int = int(cost_info["total"])
		var is_narrow: bool = rect.size.x < 150.0
		var label_text: String = "%d" % total if is_narrow else "%d Hurda" % total
		var font_size: int = 14
		var text_size: Vector2 = font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		var icon_sz: float = 18.0
		var gap: float = 6.0
		var pad_x: float = 10.0
		var content_w: float = icon_sz + gap + text_size.x
		var pill_w: float = minf(rect.size.x - 14.0, content_w + pad_x * 2.0)
		var pill_h: float = 30.0
		var center: Vector2 = rect.get_center()
		var pill_rect := Rect2(center.x - pill_w * 0.5, center.y - pill_h * 0.5, pill_w, pill_h)

		var can_afford: bool = caps >= total
		var text_col: Color = Color(0.84, 0.96, 0.84, 1.0) if can_afford else Color(0.95, 0.44, 0.40, 1.0)
		draw_rect(pill_rect, Color(0.06, 0.08, 0.10, 0.88), true)
		draw_rect(pill_rect, border_col if can_afford else Color(0.75, 0.28, 0.25, 0.9), false, 2.0)

		var start_x: float = center.x - content_w * 0.5
		if _icon_caps != null:
			draw_texture_rect(_icon_caps, Rect2(start_x, center.y - icon_sz * 0.5, icon_sz, icon_sz), false)
		draw_string(font, Vector2(start_x + icon_sz + gap, center.y + 5.0), label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, text_col)
