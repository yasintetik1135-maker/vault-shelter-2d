extends Node2D
class_name VaultManager

## Phase 3 Vault Manager:
## - 8-floor underground grid (strictly >= col 1, aligned with Vault Door left edge)
## - Build, Excavate, Auto-Merge (2x/3x), Upgrade (Lv 1-3), Demolish with connectivity lock
## - Named Pixel Dwellers with 5 stats, Equipment, Meds, Drag-and-Drop assignment, On-Demand Elevator Cab
## - Real-time Energy/Water/Food/Medbay/Science economy, Production & Collect popups, Rush & Fire Crisis
## - Wasteland Expeditions with live Turkish event logs & loot collection
## - Periodic Raider Door Attacks & room-by-room Combat

signal vault_state_changed(state: Dictionary)
signal room_selected(room: VaultRoom)
signal dweller_selected(dweller: PixelDweller)
signal build_mode_changed(room_id: String)
signal feedback_message(text: String)
signal empty_space_tapped()
signal resource_collected(world_pos: Vector2, resource_key: String)
signal expedition_setup_requested(dweller: PixelDweller)

const NUM_FLOORS: int = 8
const NUM_COLS: int = 7
const MIN_BUILDABLE_COL: int = 1   # Never build left of Vault Blast Door (x=100)
const ELEVATOR_COL: int = 3

const CELL_WIDTH: float = 240.0
const ELEVATOR_WIDTH: float = 120.0
const FLOOR_HEIGHT: float = 168.0
const GRID_ORIGIN_Y: float = 480.0
const ELEVATOR_X: float = 580.0
const ELEVATOR_SPEED: float = 280.0  # ~22% faster elevator cab

const WANDERER_NAMES: Array[String] = [
	"Arda", "Selin", "Tarik", "Mina", "Bora", "Elif", "Cem", "Nehir", "Ozan", "Zeynep"
]

const LOOT_POOL_ITEMS: Array[String] = [
	"wpn_rusty_pipe", "wpn_pistol_10mm", "wpn_shotgun", "wpn_laser_rifle",
	"out_engineer", "out_scout", "out_chef", "out_steel_vest", "out_lucky_coat"
]

var rooms_defs: Dictionary = {}
var items_defs: Dictionary = {}
var grid_config: Dictionary = {}

# Live Vault Resources
var caps: int = 1200
var energy: float = 85.0
var water: float = 34.0
var food: float = 34.0
var energy_max: int = 100
var water_max: int = 40
var food_max: int = 40
var dwellers_max: int = 6
var item_storage_max: int = 12

# Phase 3 Inventory & Medical Supplies
var inventory_items: Array[String] = [
	"wpn_rusty_pipe", "wpn_pistol_10mm", "out_engineer", "out_scout"
]
var stimpaks: int = 3
var radaways: int = 2
var stimpak_max: int = 10
var radaway_max: int = 10

var _grid: Array = []          # [floor][col] -> VaultRoom or null
var _rooms: Array[VaultRoom] = []
var _dwellers: Array[PixelDweller] = []
var _visitors: Array[PixelDweller] = []
var _raiders: Array[RaiderUnit] = []
var _expeditions: Array[Dictionary] = []
var _build_counts: Dictionary = {}

var _rooms_container: Node2D
var _dwellers_container: Node2D
var _raiders_container: Node2D
var _fx_container: Node2D
var _elevator_car: Sprite2D
var _elevator_light: PointLight2D
var _icon_caps: Texture2D

var _build_room_id: String = ""
var _valid_cells: Array[Vector2i] = []
var _selected_room: VaultRoom = null
var _selected_dweller: PixelDweller = null
var _dragged_dweller: PixelDweller = null

var _pulse_time: float = 0.0
var _hud_sync_timer: float = 0.0
var _visitor_timer: float = 12.0  # First wasteland wanderer arrives 12s after start
var _visitor_name_idx: int = 0

# Raider Door Attack state
var _raid_timer: float = 130.0
var _raid_active: bool = false
var _raid_breached: bool = false
var _raid_door_hp: float = 100.0
var _raid_door_max_hp: float = 100.0
var _raid_room_queue: Array[VaultRoom] = []
var _raid_current_room: VaultRoom = null
var _raid_combat_timer: float = 0.0
var _raid_room_clear_timer: float = 0.0

# On-demand real Elevator state machine
enum ElevState { IDLE, TO_PICKUP, TO_DEST }
var _elev_state: ElevState = ElevState.IDLE
var _elev_queue: Array[Dictionary] = []
var _elev_current_job: Dictionary = {}
var _elev_y: float = GRID_ORIGIN_Y + 26.0


func _ready() -> void:
	_icon_caps = load("res://assets/sprites/icon_caps.png")
	_load_rooms_data()
	_load_items_data()
	_init_grid()

	_rooms_container = Node2D.new()
	_rooms_container.name = "Rooms"
	add_child(_rooms_container)

	_dwellers_container = Node2D.new()
	_dwellers_container.name = "Dwellers"
	_dwellers_container.z_index = 8
	add_child(_dwellers_container)

	_raiders_container = Node2D.new()
	_raiders_container.name = "Raiders"
	_raiders_container.z_index = 9
	add_child(_raiders_container)

	_fx_container = Node2D.new()
	_fx_container.name = "FloatingFX"
	_fx_container.z_index = 30
	add_child(_fx_container)

	_setup_elevator_car()
	_build_starter_vault()
	_recalculate_caps_and_power()
	energy = float(energy_max) * 0.85
	water = float(water_max) * 0.84
	food = float(food_max) * 0.84
	_emit_state()


func _process(delta: float) -> void:
	_pulse_time += delta
	if not _build_room_id.is_empty() or _dragged_dweller != null:
		queue_redraw()

	_tick_elevator(delta)
	_tick_economy_and_rooms(delta)
	_tick_visitor_spawner(delta)
	_tick_expeditions(delta)
	_tick_raid(delta)

	_hud_sync_timer += delta
	if _hud_sync_timer >= 0.4:
		_hud_sync_timer = 0.0
		_emit_state()


# --- Public Queries for Camera & HUD ---

func find_dweller_at(world_pos: Vector2) -> PixelDweller:
	if not _build_room_id.is_empty():
		return null
	# Check visitors first, then vault dwellers
	for v in _visitors:
		if is_instance_valid(v) and v.has_world_point(world_pos):
			return v
	for d in _dwellers:
		if is_instance_valid(d) and d.has_world_point(world_pos):
			return d
	return null


func get_all_dwellers() -> Array[PixelDweller]:
	return _dwellers


func select_dweller_from_ui(dweller: PixelDweller) -> void:
	if dweller == null or not is_instance_valid(dweller):
		return
	cancel_build_mode()
	_select_room(null)
	_select_dweller(dweller)


func clear_selection() -> void:
	if _selected_room != null and is_instance_valid(_selected_room):
		_selected_room.set_selected(false)
	_selected_room = null
	if _selected_dweller != null and is_instance_valid(_selected_dweller):
		_selected_dweller.set_selected(false)
	_selected_dweller = null


func get_room_occupants(room: VaultRoom) -> Array[PixelDweller]:
	var list: Array[PixelDweller] = []
	for d in _dwellers:
		if is_instance_valid(d) and d.assigned_room == room:
			list.append(d)
	return list


func get_room_active_workers(room: VaultRoom) -> Array[PixelDweller]:
	var list: Array[PixelDweller] = []
	for d in _dwellers:
		if is_instance_valid(d) and d.is_actively_working_in(room):
			list.append(d)
	return list


func get_room_rush_risk(room: VaultRoom) -> int:
	if room == null:
		return 25
	var luck_sum: int = 0
	for d in get_room_occupants(room):
		luck_sum += d.get_stat("L")
	return room.get_rush_risk_percent(luck_sum)


func get_buildable_room_defs() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var order: Array[String] = [
		"power_generator",
		"water_treatment",
		"hydroponics",
		"medbay",
		"science_lab",
		"living_quarters",
		"storage",
		"elevator",
	]
	for rid in order:
		if rooms_defs.has(rid):
			result.append(rooms_defs[rid])
	return result


func get_item_def(item_id: String) -> Dictionary:
	return items_defs.get(item_id, {})


func get_inventory_summary() -> Dictionary:
	var weapons: Dictionary = {}
	var outfits: Dictionary = {}
	for iid in inventory_items:
		var def: Dictionary = items_defs.get(iid, {})
		var t: String = str(def.get("type", ""))
		if t == "weapon":
			weapons[iid] = int(weapons.get(iid, 0)) + 1
		elif t == "outfit":
			outfits[iid] = int(outfits.get(iid, 0)) + 1
	return {
		"weapons": weapons,
		"outfits": outfits,
		"total_items": inventory_items.size(),
		"max_items": item_storage_max,
		"stimpaks": stimpaks,
		"stimpak_max": stimpak_max,
		"radaways": radaways,
		"radaway_max": radaway_max,
	}


func get_expeditions() -> Array[Dictionary]:
	return _expeditions


func cycle_dweller_weapon(dweller: PixelDweller) -> void:
	if dweller == null or not is_instance_valid(dweller) or dweller.is_visitor:
		return
	var avail: Array[String] = []
	for iid in inventory_items:
		var def: Dictionary = items_defs.get(iid, {})
		if str(def.get("type", "")) == "weapon" and not avail.has(iid):
			avail.append(iid)

	var prev_id: String = dweller.equipped_weapon_id
	if avail.is_empty():
		if not prev_id.is_empty():
			inventory_items.append(prev_id)
			dweller.equip_weapon("", {})
			feedback_message.emit("%s silahını depoya bıraktı." % dweller.dweller_name)
			_emit_state()
			dweller_selected.emit(dweller)
		else:
			feedback_message.emit("Depoda kuşanılacak silah yok.")
		return

	# Pick next weapon in sorted list; if prev was equipped, return it to inventory
	avail.sort()
	var pick_id: String = avail[0]
	if not prev_id.is_empty():
		for cid in avail:
			if cid > prev_id:
				pick_id = cid
				break
		inventory_items.append(prev_id)
	var idx: int = inventory_items.find(pick_id)
	if idx >= 0:
		inventory_items.remove_at(idx)
	var wdef: Dictionary = items_defs.get(pick_id, {})
	dweller.equip_weapon(pick_id, wdef)
	feedback_message.emit("%s → %s kuşandı (%d-%d Hasar)." % [
		dweller.dweller_name, str(wdef.get("name", pick_id)),
		int(wdef.get("damage_min", 2)), int(wdef.get("damage_max", 4))
	])
	_emit_state()
	dweller_selected.emit(dweller)


func cycle_dweller_outfit(dweller: PixelDweller) -> void:
	if dweller == null or not is_instance_valid(dweller) or dweller.is_visitor:
		return
	var avail: Array[String] = []
	for iid in inventory_items:
		var def: Dictionary = items_defs.get(iid, {})
		if str(def.get("type", "")) == "outfit" and not avail.has(iid):
			avail.append(iid)

	var prev_id: String = dweller.equipped_outfit_id
	if avail.is_empty():
		if not prev_id.is_empty():
			inventory_items.append(prev_id)
			dweller.equip_outfit("", {})
			feedback_message.emit("%s kıyafetini depoya bıraktı." % dweller.dweller_name)
			_emit_state()
			dweller_selected.emit(dweller)
		else:
			feedback_message.emit("Depoda kuşanılacak kıyafet yok.")
		return

	avail.sort()
	var pick_id: String = avail[0]
	if not prev_id.is_empty():
		for cid in avail:
			if cid > prev_id:
				pick_id = cid
				break
		inventory_items.append(prev_id)
	var idx: int = inventory_items.find(pick_id)
	if idx >= 0:
		inventory_items.remove_at(idx)
	var odef: Dictionary = items_defs.get(pick_id, {})
	dweller.equip_outfit(pick_id, odef)
	feedback_message.emit("%s → %s giydi." % [dweller.dweller_name, str(odef.get("name", pick_id))])
	_emit_state()
	dweller_selected.emit(dweller)


func use_stimpak_on(dweller: PixelDweller) -> void:
	if dweller == null or not is_instance_valid(dweller):
		return
	if stimpaks <= 0:
		feedback_message.emit("Depoda Stimpack kalmadı! Revir inşa et.")
		return
	if dweller.hp >= dweller.max_hp - 0.5:
		feedback_message.emit("%s zaten tam sağlıklı." % dweller.dweller_name)
		return
	stimpaks -= 1
	dweller.use_stimpak()
	_spawn_floating_text(dweller.global_position + Vector2(0, -68), "+CAN", Color(0.45, 0.96, 0.52, 1.0))
	feedback_message.emit("%s için Stimpack kullanıldı (Kalan: %d)." % [dweller.dweller_name, stimpaks])
	_emit_state()
	dweller_selected.emit(dweller)


func use_radaway_on(dweller: PixelDweller) -> void:
	if dweller == null or not is_instance_valid(dweller):
		return
	if radaways <= 0:
		feedback_message.emit("Depoda RadAway kalmadı! Bilim Laboratuvarı inşa et.")
		return
	if dweller.radiation <= 0.5:
		feedback_message.emit("%s radyasyon etkisinde değil." % dweller.dweller_name)
		return
	radaways -= 1
	dweller.use_radaway()
	_spawn_floating_text(dweller.global_position + Vector2(0, -68), "-RAD", Color(0.95, 0.80, 0.35, 1.0))
	feedback_message.emit("%s için RadAway kullanıldı (Kalan: %d)." % [dweller.dweller_name, radaways])
	_emit_state()
	dweller_selected.emit(dweller)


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


# --- Drag-and-Drop Handling ---

func on_dweller_drag_started(dweller: Node2D, world_pos: Vector2) -> void:
	if not (dweller is PixelDweller):
		return
	cancel_build_mode()
	_select_room(null)
	_select_dweller(null)
	_dragged_dweller = dweller as PixelDweller
	_dragged_dweller.begin_drag(world_pos)
	_update_room_drag_highlights(_dragged_dweller)
	queue_redraw()


func on_dweller_drag_moved(world_pos: Vector2) -> void:
	if _dragged_dweller != null:
		_dragged_dweller.update_drag(world_pos)


func on_dweller_drag_ended(world_pos: Vector2) -> void:
	if _dragged_dweller == null:
		return
	var d: PixelDweller = _dragged_dweller
	_dragged_dweller = null
	_clear_room_drag_highlights()
	queue_redraw()

	# Dropping an existing vault dweller onto the open Wasteland road -> Expedition Setup!
	if not d.is_visitor and world_pos.x < 100.0 and world_pos.y >= 440.0 and world_pos.y <= 720.0:
		d.cancel_drag()
		if _raid_active:
			feedback_message.emit("Baskın sürerken keşfe çıkılamaz!")
			return
		expedition_setup_requested.emit(d)
		return

	var target_room: VaultRoom = _find_room_at(world_pos)
	if target_room == null or target_room.room_id == "elevator" or target_room.get_max_dwellers() <= 0:
		d.cancel_drag()
		return

	# Admitting a wasteland visitor waiting outside the Blast Door
	if d.is_visitor:
		if _dwellers.size() >= dwellers_max:
			d.cancel_drag()
			feedback_message.emit("Yaşam Alanı kapasitesi dolu (%d/%d)! Yeni Yaşam Alanı kur." % [_dwellers.size(), dwellers_max])
			return
		var dest_room: VaultRoom = _find_room_with_free_slot(target_room)
		if dest_room == null:
			d.cancel_drag()
			feedback_message.emit("Tüm odalar dolu! Yeni bir oda inşa et.")
			return
		_visitors.erase(d)
		_reposition_waiting_visitors()
		_dwellers.append(d)
		d.elevator_requested.connect(_on_dweller_requested_elevator)
		var entrance: VaultRoom = _find_vault_entrance()
		if entrance != null:
			entrance.play_vault_door_open_close()
		_assign_dweller_to_room(d, dest_room)
		_emit_state()
		if dest_room != target_room:
			feedback_message.emit("%s dolu odadan boş odaya yönlendirildi → %s!" % [d.dweller_name, str(dest_room.room_def.get("name", ""))])
		else:
			feedback_message.emit("%s sığınağa kabul edildi → %s!" % [d.dweller_name, str(dest_room.room_def.get("name", ""))])
		return

	if d.assigned_room == target_room:
		d.cancel_drag()
		return

	_assign_dweller_to_room(d, target_room)
	feedback_message.emit("%s → %s görevine gönderildi." % [d.dweller_name, str(target_room.room_def.get("name", ""))])


func _find_room_with_free_slot(preferred: VaultRoom, exclude_room: VaultRoom = null) -> VaultRoom:
	if preferred != null and preferred != exclude_room and preferred.room_id != "elevator":
		if get_room_occupants(preferred).size() < preferred.get_max_dwellers():
			return preferred
	# Prefer living quarters & production rooms with open slots, then any other room
	for r in _rooms:
		if r == exclude_room or r.room_id == "elevator" or r.room_id == "vault_entrance":
			continue
		if get_room_occupants(r).size() < r.get_max_dwellers():
			return r
	var entrance: VaultRoom = _find_vault_entrance()
	if entrance != null and entrance != exclude_room:
		if get_room_occupants(entrance).size() < entrance.get_max_dwellers():
			return entrance
	return null


func _assign_dweller_to_room(dweller: PixelDweller, target_room: VaultRoom) -> void:
	var old_room: VaultRoom = dweller.assigned_room as VaultRoom
	var occupants: Array[PixelDweller] = get_room_occupants(target_room)
	var max_occ: int = target_room.get_max_dwellers()

	# If target room is full, swap the occupant with the lowest affinity stat back to old_room
	if occupants.size() >= max_occ and old_room != null:
		var stat_key: String = target_room.get_affinity_stat_key()
		var swap_target: PixelDweller = occupants[0]
		for cand in occupants:
			if cand.get_stat(stat_key) < swap_target.get_stat(stat_key):
				swap_target = cand
		swap_target.command_move_to_room(old_room)

	dweller.command_move_to_room(target_room)


func _update_room_drag_highlights(dweller: PixelDweller) -> void:
	for room in _rooms:
		if room.room_id == "elevator" or room.get_max_dwellers() <= 0:
			room.set_drag_highlight(0, "")
			continue
		var stat_key: String = room.get_affinity_stat_key()
		var stat_lbl: String = room.get_affinity_stat_label()
		var val: int = dweller.get_stat(stat_key)
		var occ: int = get_room_occupants(room).size()
		var mode: int = 1 if occ < room.get_max_dwellers() else 2
		var tag: String = "%s: %d" % [stat_lbl, val]
		room.set_drag_highlight(mode, tag)


func _clear_room_drag_highlights() -> void:
	for room in _rooms:
		room.set_drag_highlight(0, "")


# --- Build Mode & Tap Handling ---

func set_build_mode(room_id: String) -> void:
	_select_room(null)
	_select_dweller(null)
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
		cancel_build_mode()
		return

	# 1. Check if tapping a room with a ready-to-collect production icon
	var tapped_room: VaultRoom = _find_room_at(world_pos)
	if tapped_room != null and tapped_room.ready_to_collect:
		_collect_from_room(tapped_room)
		return

	# 2. Check if tapping a dweller (resident or visitor) -> open Dweller Card
	var tapped_dweller: PixelDweller = find_dweller_at(world_pos)
	if tapped_dweller != null:
		_select_room(null)
		_select_dweller(tapped_dweller)
		return

	# 3. Check if tapping an existing room -> open Room Inspector
	if tapped_room != null:
		_select_dweller(null)
		_select_room(tapped_room)
		return

	# 4. Tapped empty rock/sky -> close all panels
	_select_room(null)
	_select_dweller(null)
	empty_space_tapped.emit()


func _collect_from_room(room: VaultRoom) -> void:
	var res: Dictionary = room.collect_production()
	if res.is_empty():
		return
	var rkey: String = str(res["resource"])
	var amt: int = int(res["amount"])
	_add_resource(rkey, amt)
	var sym_map: Dictionary = {
		"energy": "⚡",
		"water": "💧",
		"food": "🍖",
		"stimpak": "STIM",
		"radaway": "RAD",
	}
	var col_map: Dictionary = {
		"energy": Color(0.98, 0.82, 0.36, 1.0),
		"water": Color(0.55, 0.86, 0.96, 1.0),
		"food": Color(0.48, 0.92, 0.54, 1.0),
		"stimpak": Color(0.96, 0.42, 0.38, 1.0),
		"radaway": Color(0.96, 0.84, 0.32, 1.0),
	}
	var origin: Vector2 = room.get_world_rect().get_center()
	_spawn_floating_text(origin, "+%d %s" % [amt, str(sym_map.get(rkey, ""))], col_map.get(rkey, Color.WHITE))
	resource_collected.emit(origin, rkey)
	_emit_state()


func rush_selected_room() -> void:
	if _selected_room == null:
		return
	var room: VaultRoom = _selected_room
	if not room.is_production_room():
		return
	if room.fire_active:
		feedback_message.emit("Yangın sürerken hızlandırma yapılamaz!")
		return
	if not room.is_powered:
		feedback_message.emit("Enerji yokken hızlandırma yapılamaz!")
		return

	var workers: Array[PixelDweller] = get_room_active_workers(room)
	if workers.is_empty():
		feedback_message.emit("Hızlandırmak için odada en az 1 çalışan sakin olmalı.")
		return

	var luck_sum: int = 0
	for w in workers:
		luck_sum += w.get_stat("L")
	var risk: int = room.get_rush_risk_percent(luck_sum)
	var roll: int = randi_range(1, 100)

	if roll > risk:
		# Rush SUCCESS!
		room.rush_heat = minf(55.0, room.rush_heat + 14.0)
		var prod: Dictionary = room.room_def.get("production", {})
		var rkey: String = str(prod.get("resource", "energy"))
		var amt: int = room.get_production_amount()
		var bonus_caps: int = 20 + luck_sum * 4
		_add_resource(rkey, amt)
		caps += bonus_caps
		room.prod_progress = 0.0
		room.ready_to_collect = false
		for w in workers:
			w.happiness = minf(100.0, w.happiness + 5.0)
			w.trigger_cheer(2.0)
		var center: Vector2 = room.get_world_rect().get_center()
		_spawn_floating_text(center + Vector2(0, -14), "RUSH BAŞARILI! +%d" % amt, Color(0.48, 0.96, 0.56, 1.0))
		_spawn_floating_text(center + Vector2(0, 12), "+%d Hurda" % bonus_caps, Color(0.96, 0.78, 0.42, 1.0))
		resource_collected.emit(center, rkey)
		resource_collected.emit(center, "caps")
		feedback_message.emit("Hızlandırma başarılı! +%d kaynak, +%d Hurda." % [amt, bonus_caps])
	else:
		# Rush FAILED -> FIRE CRISIS!
		room.rush_heat = minf(55.0, room.rush_heat + 10.0)
		room.start_fire()
		for w in workers:
			w.set_fire_mode(true)
			w.happiness = maxf(10.0, w.happiness - 6.0)
		_spawn_floating_text(room.get_world_rect().get_center(), "YANGIN!", Color(0.96, 0.36, 0.24, 1.0))
		feedback_message.emit("RUSH BAŞARISIZ! %s odasında YANGIN çıktı!" % str(room.room_def.get("name", "")))

	_emit_state()
	room_selected.emit(room)


# --- Upgrade & Demolish ---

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
		for c in range(MIN_BUILDABLE_COL, NUM_COLS):
			if c != ELEVATOR_COL and _grid[room.floor_idx][c] != null:
				return {"ok": false, "reason": "Bu katta bağlı odalar varken asansör yıkılamaz."}
		return {"ok": true, "reason": ""}

	if room.start_col < ELEVATOR_COL:
		var outer_left: int = room.start_col - 1
		if outer_left >= MIN_BUILDABLE_COL and _grid[room.floor_idx][outer_left] != null:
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

	var merged: VaultRoom = _try_auto_merge(_selected_room)
	_recalculate_caps_and_power()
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

	var entrance: VaultRoom = _find_vault_entrance()
	for d in _dwellers:
		if d.assigned_room == room:
			var fallback: VaultRoom = _find_room_with_free_slot(null, room)
			if fallback == null:
				fallback = entrance
			if fallback != null:
				d.command_move_to_room(fallback)

	_remove_room_from_grid(room)
	_recalculate_caps_and_power()
	_select_room(null)
	_emit_state()
	feedback_message.emit("Oda yıkıldı (+%d Hurda iade)." % refund)


# --- Internal Economy, Fire, Elevator & Visitor Loops ---

func _tick_economy_and_rooms(delta: float) -> void:
	# 1. Gentle balanced resource consumption (35% softer Water & Food drain in Phase 3)
	var powered_non_gen: int = 0
	for r in _rooms:
		if r.room_id != "power_generator" and r.room_id != "vault_entrance" and r.is_powered:
			powered_non_gen += r.width_cells

	var inside_count: int = 0
	for d in _dwellers:
		if is_instance_valid(d) and not _is_dweller_on_expedition(d):
			inside_count += 1

	var energy_drain: float = (0.045 + float(powered_non_gen) * 0.072) * delta
	var water_drain: float = float(inside_count) * 0.036 * delta
	var food_drain: float = float(inside_count) * 0.036 * delta

	energy = maxf(0.0, energy - energy_drain)
	water = maxf(0.0, water - water_drain)
	food = maxf(0.0, food - food_drain)

	# 2. Power blackout check for rooms furthest from generators
	_update_room_power_states()

	# 3. Tick production & fire fighting per room
	for r in _rooms:
		var workers: Array[PixelDweller] = get_room_active_workers(r)
		if r.fire_active:
			for w in workers:
				w.set_fire_mode(true)
				w.hp = maxf(15.0, w.hp - delta * 2.2)
			var extinguished: bool = r.extinguish_tick(delta, workers.size())
			if extinguished:
				for w in workers:
					w.set_fire_mode(false)
					w.happiness = minf(100.0, w.happiness + 4.0)
				caps += 15
				_spawn_floating_text(r.get_world_rect().get_center(), "SÖNDÜRÜLDÜ! +15 Hurda", Color(0.55, 0.90, 0.56, 1.0))
				feedback_message.emit("%s yangını söndürüldü (+15 Hurda)." % str(r.room_def.get("name", "")))
		elif r.is_production_room() and not (_raid_active and _raid_current_room == r):
			var stat_key: String = r.get_affinity_stat_key()
			var stat_sum: int = 0
			for w in workers:
				stat_sum += w.get_stat(stat_key)
			r.tick_production(delta, stat_sum, workers.size())

	# 4. Dweller vitals based on water & food levels (skip explorers)
	var low_water: bool = water < float(water_max) * 0.12
	var low_food: bool = food < float(food_max) * 0.12
	for d in _dwellers:
		if not is_instance_valid(d) or _is_dweller_on_expedition(d):
			continue
		if low_water:
			d.radiation = minf(45.0, d.radiation + delta * 0.30)
			d.happiness = maxf(10.0, d.happiness - delta * 0.45)
		else:
			d.radiation = maxf(0.0, d.radiation - delta * 0.25)

		if low_food:
			d.hp = maxf(15.0, d.hp - delta * 0.35)
			d.happiness = maxf(10.0, d.happiness - delta * 0.45)
		else:
			var in_crisis: bool = (d.assigned_room != null and d.assigned_room.is_on_fire()) or d.state == PixelDweller.State.COMBAT
			if not in_crisis:
				d.hp = minf(d.max_hp, d.hp + delta * 0.6)
			if not low_water:
				d.happiness = minf(96.0, d.happiness + delta * 0.15)


func _update_room_power_states() -> void:
	var has_power: bool = energy > 0.5
	if has_power:
		for r in _rooms:
			r.set_powered(true)
		return

	# Out of energy: keep vault_entrance, elevator, and power_generators lit; black out furthest rooms
	for r in _rooms:
		if r.room_id == "vault_entrance" or r.room_id == "elevator" or r.room_id == "power_generator":
			r.set_powered(true)
		else:
			r.set_powered(false)


func _tick_elevator(delta: float) -> void:
	if _elevator_car == null:
		return

	if _elev_state == ElevState.IDLE:
		if not _elev_queue.is_empty():
			_elev_current_job = _elev_queue.pop_front()
			var d: Variant = _elev_current_job.get("dweller", null)
			if d == null or not is_instance_valid(d) or d.state != PixelDweller.State.WAITING_FOR_ELEVATOR:
				_elev_current_job.clear()
				return
			_elev_state = ElevState.TO_PICKUP
		return

	var target_floor: int = int(_elev_current_job["from_floor"]) if _elev_state == ElevState.TO_PICKUP else int(_elev_current_job["to_floor"])
	var target_y: float = GRID_ORIGIN_Y + 26.0 + float(target_floor) * FLOOR_HEIGHT
	var dy: float = target_y - _elev_y
	if absf(dy) <= ELEVATOR_SPEED * delta + 1.0:
		_elev_y = target_y
		_elevator_car.position.y = _elev_y
		var dweller: PixelDweller = _elev_current_job.get("dweller", null)
		if _elev_state == ElevState.TO_PICKUP:
			if dweller != null and is_instance_valid(dweller):
				dweller.enter_elevator()
				_elev_state = ElevState.TO_DEST
			else:
				_elev_state = ElevState.IDLE
				_elev_current_job.clear()
		else:
			if dweller != null and is_instance_valid(dweller):
				var dest_f: int = int(_elev_current_job["to_floor"])
				var dest_floor_y: float = GRID_ORIGIN_Y + float(dest_f + 1) * FLOOR_HEIGHT - 28.0
				dweller.exit_elevator(dest_f, dest_floor_y)
			_elev_state = ElevState.IDLE
			_elev_current_job.clear()
	else:
		_elev_y += signf(dy) * ELEVATOR_SPEED * delta
		_elevator_car.position.y = _elev_y


func _on_dweller_requested_elevator(dweller: PixelDweller, from_floor: int, to_floor: int) -> void:
	_elev_queue.append({
		"dweller": dweller,
		"from_floor": from_floor,
		"to_floor": to_floor,
	})


func _tick_visitor_spawner(delta: float) -> void:
	if _visitors.size() >= 2:
		return
	_visitor_timer -= delta
	if _visitor_timer <= 0.0:
		_visitor_timer = 45.0
		_spawn_wasteland_visitor()


func _spawn_wasteland_visitor() -> void:
	var vname: String = WANDERER_NAMES[_visitor_name_idx % WANDERER_NAMES.size()]
	_visitor_name_idx += 1
	var variant: int = randi() % 5
	var vstats: Dictionary = {
		"S": randi_range(2, 6),
		"P": randi_range(2, 6),
		"A": randi_range(2, 6),
		"E": randi_range(2, 6),
		"L": randi_range(2, 6),
	}
	var slot_idx: int = _visitors.size()
	var wait_x: float = 46.0 - float(slot_idx) * 110.0
	var visitor := PixelDweller.new()
	visitor.setup_as_visitor(vname, variant, vstats, -320.0, wait_x, GRID_ORIGIN_Y + FLOOR_HEIGHT - 28.0)
	_dwellers_container.add_child(visitor)
	_visitors.append(visitor)
	feedback_message.emit("Sığınak Kapısına yeni gezgin geldi: %s!" % vname)


func _reposition_waiting_visitors() -> void:
	for i in range(_visitors.size()):
		var v: PixelDweller = _visitors[i]
		if is_instance_valid(v):
			v.set_visitor_wait_x(46.0 - float(i) * 110.0)


# --- Phase 3: Wasteland Expedition System ---

func _is_dweller_on_expedition(d: PixelDweller) -> bool:
	for ex in _expeditions:
		if ex.get("dweller", null) == d:
			return true
	return false


func start_expedition(dweller: PixelDweller, stim_count: int, rad_count: int) -> void:
	if dweller == null or not is_instance_valid(dweller) or dweller.is_visitor:
		return
	if _is_dweller_on_expedition(dweller):
		feedback_message.emit("%s zaten keşifte!" % dweller.dweller_name)
		return
	var s_use: int = clampi(stim_count, 0, stimpaks)
	var r_use: int = clampi(rad_count, 0, radaways)
	stimpaks -= s_use
	radaways -= r_use

	var entrance: VaultRoom = _find_vault_entrance()
	if entrance != null:
		entrance.play_vault_door_open_close()

	dweller.command_depart_expedition(GRID_ORIGIN_Y + FLOOR_HEIGHT - 28.0)

	var exp_data: Dictionary = {
		"dweller": dweller,
		"elapsed": 0.0,
		"event_timer": randf_range(12.0, 16.0),
		"returning": false,
		"return_timer": 0.0,
		"ready_to_collect": false,
		"stimpaks": s_use,
		"radaways": r_use,
		"caps_found": 0,
		"items_found": [] as Array[String],
		"logs": ["[00:00] %s çorak araziye adım attı." % dweller.dweller_name] as Array[String],
	}
	_expeditions.append(exp_data)
	_emit_state()
	feedback_message.emit("%s çorak yüzey keşfine çıktı!" % dweller.dweller_name)


func recall_expedition(exp_idx: int) -> void:
	if exp_idx < 0 or exp_idx >= _expeditions.size():
		return
	var ex: Dictionary = _expeditions[exp_idx]
	if bool(ex["returning"]) or bool(ex["ready_to_collect"]):
		return
	ex["returning"] = true
	ex["return_timer"] = clampf(float(ex["elapsed"]) * 0.25, 8.0, 14.0)
	var d: PixelDweller = ex["dweller"]
	var logs: Array = ex["logs"]
	logs.append("[%s] Sığınak çağrısı alındı! Dönüş yoluna geçildi." % _fmt_exp_time(float(ex["elapsed"])))
	feedback_message.emit("%s geri çağrıldı (~%ds içinde kapıda olacak)." % [d.dweller_name, int(round(float(ex["return_timer"])))])
	_emit_state()


func collect_expedition(exp_idx: int) -> void:
	if exp_idx < 0 or exp_idx >= _expeditions.size():
		return
	var ex: Dictionary = _expeditions[exp_idx]
	if not bool(ex["ready_to_collect"]):
		return
	var d: PixelDweller = ex["dweller"]
	var found_caps: int = int(ex["caps_found"])
	var found_items: Array = ex["items_found"]
	var left_stims: int = int(ex["stimpaks"])
	var left_rads: int = int(ex["radaways"])

	caps += found_caps
	stimpaks = mini(stimpak_max, stimpaks + left_stims)
	radaways = mini(radaway_max, radaways + left_rads)
	for iid in found_items:
		inventory_items.append(str(iid))

	_expeditions.remove_at(exp_idx)

	var entrance: VaultRoom = _find_vault_entrance()
	if entrance != null:
		entrance.play_vault_door_open_close()
	var dest: VaultRoom = _find_room_with_free_slot(entrance)
	if dest == null:
		dest = entrance
	if dest != null and is_instance_valid(d):
		d.command_move_to_room(dest)
		d.trigger_cheer(2.0)

	if found_caps > 0 and entrance != null:
		var origin: Vector2 = entrance.get_world_rect().get_center()
		_spawn_floating_text(origin, "+%d Hurda" % found_caps, Color(0.96, 0.80, 0.42, 1.0))
		resource_collected.emit(origin, "caps")

	feedback_message.emit("%s keşiften döndü! +%d Hurda, %d eşya depoya eklendi." % [
		d.dweller_name, found_caps, found_items.size()
	])
	_emit_state()


func _tick_expeditions(delta: float) -> void:
	if _expeditions.is_empty():
		return
	for i in range(_expeditions.size()):
		var ex: Dictionary = _expeditions[i]
		var d: PixelDweller = ex["dweller"]
		if not is_instance_valid(d):
			continue
		if bool(ex["ready_to_collect"]):
			continue

		if bool(ex["returning"]):
			ex["return_timer"] = float(ex["return_timer"]) - delta
			if float(ex["return_timer"]) <= 0.0:
				ex["ready_to_collect"] = true
				d.command_return_from_expedition(GRID_ORIGIN_Y + FLOOR_HEIGHT - 28.0, 20.0 - float(i) * 44.0)
				var logs: Array = ex["logs"]
				logs.append("[%s] Sığınak Kapısına ulaşıldı! İçeri alınmayı bekliyor." % _fmt_exp_time(float(ex["elapsed"])))
				feedback_message.emit("%s keşiften döndü! Ganimeti topla ve içeri al." % d.dweller_name)
				_emit_state()
			continue

		ex["elapsed"] = float(ex["elapsed"]) + delta
		ex["event_timer"] = float(ex["event_timer"]) - delta
		if float(ex["event_timer"]) <= 0.0:
			ex["event_timer"] = randf_range(12.0, 18.0)
			_generate_expedition_event(ex)


func _generate_expedition_event(ex: Dictionary) -> void:
	var d: PixelDweller = ex["dweller"]
	var logs: Array = ex["logs"]
	var tstr: String = _fmt_exp_time(float(ex["elapsed"]))
	var luck: int = d.get_stat("L")
	var perc: int = d.get_stat("P")
	var endu: int = d.get_stat("E")
	var w_avg: float = float(d.weapon_dmg_min + d.weapon_dmg_max) * 0.5

	var roll: int = randi_range(1, 100)
	if roll <= 38:
		# Scavenge Hurda / Caps
		var locs: Array[String] = [
			"Terk edilmiş benzinlik",
			"Çökmüş hastane deposu",
			"Paslı konvoy enkazı",
			"Eski metro istasyonu",
		]
		var loc: String = locs[randi() % locs.size()]
		var found: int = randi_range(18, 42) + luck * 5 + perc * 2
		ex["caps_found"] = int(ex["caps_found"]) + found
		logs.append("[%s] %s tarandı: +%d Hurda bulundu." % [tstr, loc, found])
	elif roll <= 68:
		# Mutant / Raider encounter
		var foes: Array[String] = ["Radyasyonlu Mutant", "Çöl Akrebi", "Yalnız Yağmacı", "Vahşi Gulyabani"]
		var foe: String = foes[randi() % foes.size()]
		var dmg: float = maxf(6.0, randf_range(12.0, 26.0) - w_avg * 0.85 - float(endu) * 0.9)
		var rad: float = randf_range(3.0, 8.0)
		d.hp = maxf(10.0, d.hp - dmg)
		d.radiation = minf(60.0, d.radiation + rad)
		var bounty: int = randi_range(15, 34) + luck * 3
		ex["caps_found"] = int(ex["caps_found"]) + bounty
		logs.append("[%s] %s ile çatışma! -%d Can, +%d Hurda." % [tstr, foe, int(round(dmg)), bounty])
	else:
		# Item loot discovery!
		var iid: String = LOOT_POOL_ITEMS[randi() % LOOT_POOL_ITEMS.size()]
		var idef: Dictionary = items_defs.get(iid, {})
		var iname: String = str(idef.get("name", iid))
		var items_arr: Array = ex["items_found"]
		items_arr.append(iid)
		logs.append("[%s] Kilitli sandık açıldı: %s bulundu!" % [tstr, iname])

	# Auto-use Stimpack if HP < 52%
	if d.hp < d.max_hp * 0.52 and int(ex["stimpaks"]) > 0:
		ex["stimpaks"] = int(ex["stimpaks"]) - 1
		d.hp = minf(d.max_hp, d.hp + d.max_hp * 0.5)
		logs.append("[%s] Otomatik Stimpack kullanıldı (Kalan: %d)." % [tstr, int(ex["stimpaks"])])

	# Auto-use RadAway if Rad >= 20%
	if d.radiation >= 20.0 and int(ex["radaways"]) > 0:
		ex["radaways"] = int(ex["radaways"]) - 1
		d.radiation = maxf(0.0, d.radiation - 50.0)
		logs.append("[%s] Otomatik RadAway kullanıldı (Kalan: %d)." % [tstr, int(ex["radaways"])])

	# Safety auto-recall if HP critical and out of Stimpacks
	if d.hp <= d.max_hp * 0.24 and int(ex["stimpaks"]) <= 0:
		ex["returning"] = true
		ex["return_timer"] = 9.0
		logs.append("[%s] Can kritik seviyede! Acil dönüş başlatıldı." % tstr)

	if logs.size() > 28:
		logs.pop_front()


func _fmt_exp_time(sec: float) -> String:
	var s: int = int(sec)
	return "%02d:%02d" % [s / 60, s % 60]


# --- Phase 3: Raider Door Attacks & Combat ---

func _tick_raid(delta: float) -> void:
	if not _raid_active:
		var inside_dwellers: int = 0
		for d in _dwellers:
			if is_instance_valid(d) and not _is_dweller_on_expedition(d):
				inside_dwellers += 1
		if inside_dwellers >= 3 and not _any_room_on_fire():
			_raid_timer -= delta
			if _raid_timer <= 0.0:
				_raid_timer = randf_range(185.0, 240.0)
				_start_raider_attack()
		return

	# Remove dead raiders
	for i in range(_raiders.size() - 1, -1, -1):
		var ra: RaiderUnit = _raiders[i]
		if not is_instance_valid(ra) or ra.state == RaiderUnit.State.DEAD:
			if is_instance_valid(ra):
				ra.queue_free()
			_raiders.remove_at(i)

	if _raiders.is_empty():
		_finish_raid(true)
		return

	var entrance: VaultRoom = _find_vault_entrance()
	if not _raid_breached:
		var attackers_at_door: int = 0
		for ra in _raiders:
			if ra.state == RaiderUnit.State.ATTACKING_DOOR:
				attackers_at_door += 1
		if attackers_at_door > 0:
			_raid_door_hp = maxf(0.0, _raid_door_hp - float(attackers_at_door) * 6.5 * delta)
			if entrance != null:
				entrance.set_door_hp_display(true, _raid_door_hp / maxf(1.0, _raid_door_max_hp))
			if _raid_door_hp <= 0.0:
				_breach_vault_door()
		return

	# Raiders have breached inside -> fight room by room
	if _raid_current_room == null or not is_instance_valid(_raid_current_room):
		_advance_raiders_to_next_room()
		return

	var fighting_raiders: Array[RaiderUnit] = []
	for ra in _raiders:
		if ra.state == RaiderUnit.State.FIGHTING_IN_ROOM:
			fighting_raiders.append(ra)
	if fighting_raiders.is_empty():
		return

	var defenders: Array[PixelDweller] = get_room_active_workers(_raid_current_room)
	if defenders.is_empty():
		_raid_room_clear_timer += delta
		if _raid_room_clear_timer >= 3.2:
			_raid_room_clear_timer = 0.0
			_advance_raiders_to_next_room()
		return

	_raid_room_clear_timer = 0.0
	for def in defenders:
		def.set_combat_mode(true)

	_raid_combat_timer += delta
	if _raid_combat_timer >= 0.85:
		_raid_combat_timer = 0.0
		# Defenders shoot raiders
		for def in defenders:
			if _raiders.is_empty():
				break
			var target: RaiderUnit = fighting_raiders[randi() % fighting_raiders.size()]
			if not is_instance_valid(target) or target.state == RaiderUnit.State.DEAD:
				continue
			var dmg: int = def.roll_weapon_damage() + int(def.get_stat("S") / 3)
			def.play_combat_shot(target.position.x)
			_spawn_floating_text(target.position + Vector2(0, -64), "-%d" % dmg, Color(0.98, 0.86, 0.36, 1.0))
			if target.take_damage(float(dmg)):
				_spawn_floating_text(target.position + Vector2(0, -82), "ETKİSİZ!", Color(0.45, 0.96, 0.52, 1.0))

		# Surviving raiders shoot back
		for ra in fighting_raiders:
			if not is_instance_valid(ra) or ra.state == RaiderUnit.State.DEAD:
				continue
			var victim: PixelDweller = defenders[randi() % defenders.size()]
			var rdmg: float = maxf(2.0, randf_range(4.0, 7.5) - float(victim.get_stat("E")) * 0.35)
			ra.fire_visual(victim.position.x)
			victim.hp = maxf(12.0, victim.hp - rdmg)
			_spawn_floating_text(victim.position + Vector2(0, -64), "-%d" % int(round(rdmg)), Color(0.96, 0.34, 0.28, 1.0))


func _start_raider_attack() -> void:
	var entrance: VaultRoom = _find_vault_entrance()
	if entrance == null:
		return
	_raid_active = true
	_raid_breached = false
	_raid_door_max_hp = 90.0 + float(entrance.level - 1) * 45.0
	_raid_door_hp = _raid_door_max_hp
	_raid_current_room = null
	_raid_room_queue.clear()
	_raid_combat_timer = 0.0
	_raid_room_clear_timer = 0.0

	entrance.set_raid_alarm(true)
	entrance.set_door_hp_display(true, 1.0)

	var raider_count: int = 2 if _dwellers.size() < 6 else 3
	var road_y: float = GRID_ORIGIN_Y + FLOOR_HEIGHT - 28.0
	for i in range(raider_count):
		var ra := RaiderUnit.new()
		ra.setup(-310.0 - float(i) * 52.0, 74.0 - float(i) * 38.0, road_y, 58.0 + float(_dwellers.size()) * 3.0)
		_raiders_container.add_child(ra)
		_raiders.append(ra)

	feedback_message.emit("ALARM! %d Yağmacı Sığınak Kapısına saldırıyor!" % raider_count)
	_emit_state()


func _breach_vault_door() -> void:
	_raid_breached = true
	var entrance: VaultRoom = _find_vault_entrance()
	if entrance != null:
		entrance.force_vault_door_open(true)
		entrance.set_door_hp_display(false, 0.0)
	_raid_room_queue.clear()
	for r in _rooms:
		if r.floor_idx == 0 and r.room_id != "elevator":
			_raid_room_queue.append(r)
	_raid_room_queue.sort_custom(func(a: VaultRoom, b: VaultRoom) -> bool:
		return a.start_col < b.start_col
	)
	feedback_message.emit("Sığınak Kapısı kırıldı! Yağmacılar içeri giriyor!")
	_advance_raiders_to_next_room()


func _advance_raiders_to_next_room() -> void:
	if _raid_current_room != null and is_instance_valid(_raid_current_room):
		_raid_current_room.set_raid_alarm(false)
		for d in get_room_occupants(_raid_current_room):
			d.set_combat_mode(false)

	if _raid_room_queue.is_empty():
		# Raiders stole some caps and fled
		var stolen: int = mini(caps, 45)
		caps -= stolen
		feedback_message.emit("Yağmacılar %d Hurda yağmalayıp kaçtı!" % stolen)
		_finish_raid(false)
		return

	_raid_current_room = _raid_room_queue.pop_front()
	_raid_current_room.set_raid_alarm(true)
	for ra in _raiders:
		if is_instance_valid(ra) and ra.state != RaiderUnit.State.DEAD:
			ra.command_invade_room(_raid_current_room)


func _finish_raid(defeated_by_dwellers: bool) -> void:
	_raid_active = false
	_raid_breached = false
	for ra in _raiders:
		if is_instance_valid(ra):
			ra.queue_free()
	_raiders.clear()

	for r in _rooms:
		r.set_raid_alarm(false)
		if r.room_id == "vault_entrance":
			r.set_door_hp_display(false, 1.0)
			r.force_vault_door_open(false)

	for d in _dwellers:
		if is_instance_valid(d) and d.state == PixelDweller.State.COMBAT:
			d.set_combat_mode(false)
			if defeated_by_dwellers:
				d.happiness = minf(100.0, d.happiness + 6.0)
				d.trigger_cheer(2.2)

	if defeated_by_dwellers:
		var loot_caps: int = randi_range(45, 85)
		caps += loot_caps
		var loot_msg: String = "Baskın püskürtüldü! +%d Hurda" % loot_caps
		if randf() <= 0.55:
			var drop_id: String = LOOT_POOL_ITEMS[randi() % LOOT_POOL_ITEMS.size()]
			inventory_items.append(drop_id)
			var dname: String = str(items_defs.get(drop_id, {}).get("name", drop_id))
			loot_msg += " ve %s" % dname
		loot_msg += " kazanıldı!"
		if _raid_current_room != null and is_instance_valid(_raid_current_room):
			var cpos: Vector2 = _raid_current_room.get_world_rect().get_center()
			_spawn_floating_text(cpos, "+%d Hurda" % loot_caps, Color(0.96, 0.80, 0.42, 1.0))
			resource_collected.emit(cpos, "caps")
		feedback_message.emit(loot_msg)

	_raid_current_room = null
	_raid_room_queue.clear()
	_emit_state()


func _any_room_on_fire() -> bool:
	for r in _rooms:
		if r.fire_active:
			return true
	return false


# --- Grid, Build & Auto-Merge ---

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
	_recalculate_caps_and_power()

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

	var merged_any: bool = true
	while merged_any:
		merged_any = false
		var left_col: int = current.start_col - 1
		var right_col: int = current.start_col + current.width_cells

		if left_col >= MIN_BUILDABLE_COL and left_col != ELEVATOR_COL:
			var left_room: VaultRoom = _grid[f][left_col]
			if _can_merge(left_room, current, max_w):
				current = _merge_two_rooms(left_room, current)
				merged_any = true
				continue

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

	# Strictly col >= MIN_BUILDABLE_COL (1) on ALL floors -> never builds under open wasteland road!
	for f in range(NUM_FLOORS):
		for c in range(MIN_BUILDABLE_COL, NUM_COLS):
			if c == ELEVATOR_COL:
				continue
			if _grid[f][c] != null:
				continue
			var has_left: bool = (c > MIN_BUILDABLE_COL and _grid[f][c - 1] != null)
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


func _spawn_dweller(p_name: String, variant: int, p_stats: Dictionary, room: VaultRoom) -> void:
	var dweller := PixelDweller.new()
	var b: Dictionary = room.get_walkable_bounds()
	dweller.setup(p_name, variant, p_stats, room, float(b["min_x"]), float(b["max_x"]), float(b["floor_y"]), room.floor_idx)
	dweller.elevator_requested.connect(_on_dweller_requested_elevator)
	_dwellers_container.add_child(dweller)
	_dwellers.append(dweller)


func _build_starter_vault() -> void:
	var entrance: VaultRoom = _spawn_room("vault_entrance", 0, 1, 2, 1, 0)
	_spawn_room("elevator", 0, ELEVATOR_COL, 1, 1, 0)
	_spawn_room("elevator", 1, ELEVATOR_COL, 1, 1, 0)
	var starter_power: VaultRoom = _spawn_room("power_generator", 0, 4, 1, 1, 100)
	_build_counts["power_generator"] = 1

	# 4 named starter dwellers matching HUD 4/6 exactly
	_spawn_dweller("Kaya", 0, {"S": 5, "P": 2, "A": 3, "E": 4, "L": 3}, starter_power)
	_spawn_dweller("Mert", 3, {"S": 4, "P": 3, "A": 2, "E": 5, "L": 4}, starter_power)
	_spawn_dweller("Eren", 1, {"S": 2, "P": 5, "A": 3, "E": 3, "L": 3}, entrance)
	_spawn_dweller("Defne", 2, {"S": 2, "P": 3, "A": 5, "E": 3, "L": 4}, entrance)


func _setup_elevator_car() -> void:
	_elevator_car = Sprite2D.new()
	_elevator_car.texture = load("res://assets/sprites/elevator_car.png")
	_elevator_car.centered = false
	_elevator_car.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_elevator_car.scale = Vector2(3.0, 3.0)
	_elev_y = GRID_ORIGIN_Y + 26.0
	_elevator_car.position = Vector2(ELEVATOR_X + 12.0, _elev_y)
	_elevator_car.z_index = 5
	add_child(_elevator_car)

	_elevator_light = PointLight2D.new()
	_elevator_light.texture = load("res://assets/sprites/light_radial.png")
	_elevator_light.color = Color(0.95, 0.71, 0.43, 1.0)
	_elevator_light.energy = 0.65
	_elevator_light.position = Vector2(16.0, 14.0)
	_elevator_light.texture_scale = 0.55
	_elevator_car.add_child(_elevator_light)


func _find_room_at(world_pos: Vector2) -> VaultRoom:
	for room in _rooms:
		if room.get_world_rect().has_point(world_pos):
			return room
	return null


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


func _select_dweller(dweller: PixelDweller) -> void:
	if _selected_dweller != null and is_instance_valid(_selected_dweller):
		_selected_dweller.set_selected(false)
	_selected_dweller = dweller
	if _selected_dweller != null:
		_selected_dweller.set_selected(true)
	dweller_selected.emit(_selected_dweller)


func _add_resource(rkey: String, amt: int) -> void:
	if rkey == "energy":
		energy = minf(float(energy_max), energy + float(amt))
	elif rkey == "water":
		water = minf(float(water_max), water + float(amt))
	elif rkey == "food":
		food = minf(float(food_max), food + float(amt))
	elif rkey == "stimpak":
		stimpaks = mini(stimpak_max, stimpaks + amt)
	elif rkey == "radaway":
		radaways = mini(radaway_max, radaways + amt)


func _spawn_floating_text(world_pos: Vector2, text: String, col: Color) -> void:
	var lbl := Label.new()
	lbl.text = text
	lbl.position = world_pos - Vector2(60.0, 16.0)
	lbl.custom_minimum_size = Vector2(120.0, 24.0)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 15)
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", Color(0.05, 0.06, 0.08, 1.0))
	lbl.add_theme_constant_override("outline_size", 3)
	_fx_container.add_child(lbl)

	var tw: Tween = create_tween()
	tw.set_parallel(true)
	tw.tween_property(lbl, "position:y", lbl.position.y - 46.0, 1.15).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "modulate:a", 0.0, 1.15).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(lbl.queue_free)


func _recalculate_caps_and_power() -> void:
	var e_cap: int = 40
	var w_cap: int = 40
	var f_cap: int = 40
	var p_cap: int = 0
	var i_cap: int = 12
	var s_cap: int = 10
	var r_cap: int = 10

	for r in _rooms:
		e_cap += r.get_storage_bonus("energy")
		w_cap += r.get_storage_bonus("water")
		f_cap += r.get_storage_bonus("food")
		p_cap += r.get_storage_bonus("population_cap")
		i_cap += r.get_storage_bonus("item_storage")
		s_cap += r.get_storage_bonus("stimpak")
		r_cap += r.get_storage_bonus("radaway")

	energy_max = e_cap
	water_max = w_cap
	food_max = f_cap
	dwellers_max = max(p_cap, _dwellers.size())
	item_storage_max = i_cap
	stimpak_max = s_cap
	radaway_max = r_cap
	energy = minf(energy, float(energy_max))
	water = minf(water, float(water_max))
	food = minf(food, float(food_max))
	stimpaks = mini(stimpaks, stimpak_max)
	radaways = mini(radaways, radaway_max)


func _emit_state() -> void:
	var hap_sum: float = 0.0
	for d in _dwellers:
		if is_instance_valid(d):
			hap_sum += d.happiness
	var avg_hap: int = int(round(hap_sum / float(maxi(1, _dwellers.size()))))

	var powered_cells: int = 0
	var deepest_floor: int = 1
	for r in _rooms:
		if r.floor_idx > deepest_floor:
			deepest_floor = r.floor_idx
		if r.room_id != "vault_entrance" and r.room_id != "power_generator":
			powered_cells += r.width_cells

	var exp_ready: int = 0
	for ex in _expeditions:
		if bool(ex.get("ready_to_collect", false)):
			exp_ready += 1

	var e_thresh: float = clampf(0.18 + float(powered_cells) * 0.025, 0.18, 0.48)
	var wf_thresh: float = clampf(0.18 + float(_dwellers.size()) * 0.022, 0.18, 0.48)

	vault_state_changed.emit({
		"energy": int(round(energy)),
		"energy_max": energy_max,
		"energy_threshold": e_thresh,
		"water": int(round(water)),
		"water_max": water_max,
		"water_threshold": wf_thresh,
		"food": int(round(food)),
		"food_max": food_max,
		"food_threshold": wf_thresh,
		"caps": caps,
		"dwellers": _dwellers.size(),
		"dwellers_max": dwellers_max,
		"happiness": avg_hap,
		"item_storage": item_storage_max,
		"item_count": inventory_items.size(),
		"stimpaks": stimpaks,
		"radaways": radaways,
		"expedition_count": _expeditions.size(),
		"expedition_ready_count": exp_ready,
		"raid_active": _raid_active,
		"room_count": _rooms.size(),
		"deepest_floor": deepest_floor,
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


func _load_items_data() -> void:
	var path: String = "res://data/items.json"
	if not FileAccess.file_exists(path):
		push_error("Missing data/items.json")
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		for it in parsed.get("items", []):
			if it is Dictionary and it.has("id"):
				items_defs[str(it["id"])] = it


func _draw() -> void:
	var font: Font = ThemeDB.fallback_font
	var pulse: float = 0.55 + 0.35 * sin(_pulse_time * 4.5)

	# Wasteland Expedition drop zone highlight when dragging an existing vault dweller
	if _dragged_dweller != null and not _dragged_dweller.is_visitor:
		var wz := Rect2(-220.0, GRID_ORIGIN_Y + 8.0, 306.0, FLOOR_HEIGHT - 16.0)
		draw_rect(wz, Color(0.24, 0.84, 0.32, 0.14 * pulse), true)
		draw_rect(wz, Color(0.32, 0.96, 0.42, 0.85), false, 3.0)
		var wlbl: String = "ÇORAK YÜZEY KEŞFİNE GÖNDER"
		var wtw: float = font.get_string_size(wlbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		var wcx: float = wz.get_center().x
		var wcy: float = wz.get_center().y
		draw_rect(Rect2(wcx - wtw * 0.5 - 12.0, wcy - 14.0, wtw + 24.0, 28.0), Color(0.04, 0.08, 0.05, 0.90), true)
		draw_rect(Rect2(wcx - wtw * 0.5 - 12.0, wcy - 14.0, wtw + 24.0, 28.0), Color(0.32, 0.96, 0.42, 0.92), false, 2.0)
		draw_string(font, Vector2(wcx - wtw * 0.5, wcy + 5.0), wlbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.55, 1.0, 0.62, 1.0))

	if _build_room_id.is_empty():
		return

	for cell in _valid_cells:
		var rect: Rect2 = get_cell_rect(cell.y, cell.x)
		var inner := rect.grow(-4.0)
		var cost_info: Dictionary = get_room_build_cost(_build_room_id, cell.y)
		var total: int = int(cost_info["total"])
		var can_afford: bool = caps >= total

		# Green when affordable; muted rust-red/amber when insufficient Scrap!
		var fill_col: Color = Color(0.369, 0.639, 0.408, 0.16 * pulse) if can_afford else Color(0.76, 0.30, 0.24, 0.14 * pulse)
		var border_col: Color = Color(0.45, 0.78, 0.48, 0.90) if can_afford else Color(0.84, 0.40, 0.30, 0.88)
		var corner_col: Color = Color(0.75, 0.95, 0.76, 1.0) if can_afford else Color(0.95, 0.62, 0.46, 0.95)

		draw_rect(inner, fill_col, true)
		draw_rect(inner, border_col, false, 3.0)

		var b: float = 14.0
		draw_line(inner.position, inner.position + Vector2(b, 0), corner_col, 3.0)
		draw_line(inner.position, inner.position + Vector2(0, b), corner_col, 3.0)
		draw_line(inner.end, inner.end - Vector2(b, 0), corner_col, 3.0)
		draw_line(inner.end, inner.end - Vector2(0, b), corner_col, 3.0)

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

		var text_col: Color = Color(0.84, 0.96, 0.84, 1.0) if can_afford else Color(0.96, 0.52, 0.44, 1.0)
		draw_rect(pill_rect, Color(0.06, 0.08, 0.10, 0.88), true)
		draw_rect(pill_rect, border_col, false, 2.0)

		var start_x: float = center.x - content_w * 0.5
		if _icon_caps != null:
			draw_texture_rect(_icon_caps, Rect2(start_x, center.y - icon_sz * 0.5, icon_sz, icon_sz), false)
		draw_string(font, Vector2(start_x + icon_sz + gap, center.y + 5.0), label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, text_col)
