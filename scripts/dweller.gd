extends Node2D
class_name PixelDweller

## Phase 3 Pixel-Art Vault Survivor (16x28 @ 3x scale, 16-frame Fallout Shelter sheet).
## Frames: 0-1 Idle | 2-5 Walk | 6-7 Work | 8-9 Dragged | 10-11 Fire Extinguisher | 12-13 Cheer | 14-15 Combat

signal elevator_requested(dweller: PixelDweller, from_floor: int, to_floor: int)
signal expedition_departed(dweller: PixelDweller)
signal expedition_arrived_home(dweller: PixelDweller)

enum State {
	IDLE_IN_ROOM,
	WALKING_TO_ELEVATOR,
	WAITING_FOR_ELEVATOR,
	RIDING_ELEVATOR,
	WALKING_TO_ROOM,
	FIGHTING_FIRE,
	COMBAT,
	CHEERING,
	VISITOR_APPROACHING,
	VISITOR_WAITING,
	EXPEDITION_DEPARTING,
	ON_EXPEDITION,
	EXPEDITION_RETURNING,
	DRAGGED,
}

const PIXEL_SCALE: float = 3.0
const WALK_SPEED: float = 52.0     # ~20% faster than Phase 2
const TRAVEL_SPEED: float = 104.0  # ~20% faster than Phase 2
const ELEVATOR_CENTER_X: float = 640.0

var dweller_name: String = "Sakin"
var variant_index: int = 0
var stats: Dictionary = {"S": 3, "P": 3, "A": 3, "E": 3, "L": 3}
var outfit_bonuses: Dictionary = {}
var equipped_weapon_id: String = ""
var equipped_outfit_id: String = ""
var weapon_dmg_min: int = 1
var weapon_dmg_max: int = 2

var max_hp: float = 100.0
var hp: float = 100.0
var radiation: float = 0.0
var happiness: float = 82.0

var is_visitor: bool = false
var state: State = State.IDLE_IN_ROOM
var current_floor: int = 0
var assigned_room: Node2D = null
var _pending_room: Node2D = null
var _pre_drag_state: State = State.IDLE_IN_ROOM
var _pre_drag_pos: Vector2 = Vector2.ZERO
var _visitor_wait_x: float = 46.0

var _sprite: Sprite2D
var _foam_spray: CPUParticles2D
var _work_sparks: CPUParticles2D
var _muzzle_fx: CPUParticles2D
var _min_x: float = 0.0
var _max_x: float = 100.0
var _floor_y: float = 620.0

var _is_walking_local: bool = false
var _is_working_pose: bool = false
var _target_x: float = 0.0
var _idle_timer: float = 1.5
var _anim_timer: float = 0.0
var _anim_frame: int = 0
var _cheer_timer: float = 0.0
var _fire_target_x: float = 0.0
var _fire_spray_spot_x: float = 0.0
var _visitor_wave_timer: float = 4.0
var _visitor_waving: float = 0.0

var _bubble_cooldown: float = 12.0
var _bubble_timer: float = 0.0
var _bubble_text: String = ""
var _is_selected: bool = false


func setup(p_name: String, p_variant: int, p_stats: Dictionary, room_node: Node2D, min_x: float, max_x: float, floor_y: float, floor_idx: int) -> void:
	dweller_name = p_name
	variant_index = p_variant % 5
	stats = p_stats.duplicate()
	outfit_bonuses.clear()
	equipped_weapon_id = ""
	equipped_outfit_id = ""
	weapon_dmg_min = 1
	weapon_dmg_max = 2
	max_hp = 80.0 + float(get_stat("E")) * 10.0
	hp = max_hp
	radiation = 0.0
	happiness = randf_range(76.0, 88.0)
	is_visitor = false
	current_floor = floor_idx
	assigned_room = room_node
	_pending_room = null
	_min_x = min_x
	_max_x = max_x
	_floor_y = floor_y
	state = State.IDLE_IN_ROOM
	_bubble_cooldown = randf_range(8.0, 22.0)

	_ensure_visuals()
	position = Vector2(randf_range(_min_x, _max_x), _floor_y)
	_target_x = position.x
	_idle_timer = randf_range(0.8, 2.4)
	_is_walking_local = false
	_is_working_pose = _should_work_in_room()
	queue_redraw()


func setup_as_visitor(p_name: String, p_variant: int, p_stats: Dictionary, spawn_x: float, wait_x: float, road_y: float) -> void:
	dweller_name = p_name
	variant_index = p_variant % 5
	stats = p_stats.duplicate()
	outfit_bonuses.clear()
	equipped_weapon_id = ""
	equipped_outfit_id = ""
	weapon_dmg_min = 1
	weapon_dmg_max = 2
	max_hp = 80.0 + float(get_stat("E")) * 10.0
	hp = max_hp
	radiation = randf_range(0.0, 8.0)
	happiness = randf_range(65.0, 78.0)
	is_visitor = true
	current_floor = 0
	assigned_room = null
	_pending_room = null
	_floor_y = road_y
	_visitor_wait_x = wait_x
	state = State.VISITOR_APPROACHING
	_visitor_wave_timer = randf_range(2.5, 5.0)
	_bubble_cooldown = 999.0

	_ensure_visuals()
	position = Vector2(spawn_x, road_y)
	_target_x = wait_x
	queue_redraw()


func set_visitor_wait_x(new_x: float) -> void:
	if not is_visitor:
		return
	_visitor_wait_x = new_x
	if absf(_visitor_wait_x - position.x) > 4.0 and state == State.VISITOR_WAITING:
		state = State.VISITOR_APPROACHING
		_target_x = _visitor_wait_x


func _ensure_visuals() -> void:
	if _sprite == null:
		_sprite = Sprite2D.new()
		_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_sprite.hframes = 16
		_sprite.vframes = 1
		_sprite.scale = Vector2(PIXEL_SCALE, PIXEL_SCALE)
		_sprite.position = Vector2(0.0, -14.0 * PIXEL_SCALE)
		add_child(_sprite)

	_sprite.texture = load("res://assets/sprites/dweller_sheet_%d.png" % variant_index)
	_sprite.frame = 0

	if _foam_spray == null:
		_foam_spray = CPUParticles2D.new()
		_foam_spray.emitting = false
		_foam_spray.amount = 28
		_foam_spray.lifetime = 0.42
		_foam_spray.spread = 14.0
		_foam_spray.gravity = Vector2(0.0, 35.0)
		_foam_spray.initial_velocity_min = 95.0
		_foam_spray.initial_velocity_max = 145.0
		_foam_spray.scale_amount_min = 3.0
		_foam_spray.scale_amount_max = 6.5
		_foam_spray.color = Color(0.92, 0.96, 1.0, 0.9)
		_foam_spray.position = Vector2(22.0, -44.0)
		_foam_spray.z_index = 14
		add_child(_foam_spray)

	if _work_sparks == null:
		_work_sparks = CPUParticles2D.new()
		_work_sparks.emitting = false
		_work_sparks.one_shot = true
		_work_sparks.explosiveness = 0.85
		_work_sparks.amount = 6
		_work_sparks.lifetime = 0.35
		_work_sparks.direction = Vector2(1.0, -0.7)
		_work_sparks.spread = 45.0
		_work_sparks.gravity = Vector2(0.0, 180.0)
		_work_sparks.initial_velocity_min = 35.0
		_work_sparks.initial_velocity_max = 75.0
		_work_sparks.scale_amount_min = 2.0
		_work_sparks.scale_amount_max = 3.5
		_work_sparks.color = Color(0.98, 0.82, 0.42, 0.95)
		_work_sparks.position = Vector2(20.0, -46.0)
		_work_sparks.z_index = 12
		add_child(_work_sparks)

	if _muzzle_fx == null:
		_muzzle_fx = CPUParticles2D.new()
		_muzzle_fx.emitting = false
		_muzzle_fx.one_shot = true
		_muzzle_fx.explosiveness = 0.92
		_muzzle_fx.amount = 6
		_muzzle_fx.lifetime = 0.16
		_muzzle_fx.spread = 24.0
		_muzzle_fx.gravity = Vector2.ZERO
		_muzzle_fx.initial_velocity_min = 75.0
		_muzzle_fx.initial_velocity_max = 135.0
		_muzzle_fx.scale_amount_min = 2.5
		_muzzle_fx.scale_amount_max = 4.5
		_muzzle_fx.color = Color(0.98, 0.86, 0.38, 0.95)
		_muzzle_fx.position = Vector2(22.0, -44.0)
		_muzzle_fx.z_index = 14
		add_child(_muzzle_fx)


func get_base_stat(key: String) -> int:
	return int(stats.get(key, 2))


func get_stat_bonus(key: String) -> int:
	return int(outfit_bonuses.get(key, 0))


func get_stat(key: String) -> int:
	return clampi(get_base_stat(key) + get_stat_bonus(key), 1, 10)


func equip_weapon(item_id: String, item_def: Dictionary) -> void:
	equipped_weapon_id = item_id
	if item_id.is_empty() or item_def.is_empty():
		weapon_dmg_min = 1
		weapon_dmg_max = 2
	else:
		weapon_dmg_min = int(item_def.get("damage_min", 2))
		weapon_dmg_max = int(item_def.get("damage_max", 4))


func equip_outfit(item_id: String, item_def: Dictionary) -> void:
	equipped_outfit_id = item_id
	var prev_max: float = max_hp
	outfit_bonuses.clear()
	if not item_id.is_empty() and item_def.has("stat_bonuses"):
		var sb: Variant = item_def["stat_bonuses"]
		if sb is Dictionary:
			outfit_bonuses = sb.duplicate()
	max_hp = 80.0 + float(get_stat("E")) * 10.0
	if max_hp > prev_max:
		hp = minf(max_hp, hp + (max_hp - prev_max))
	else:
		hp = minf(max_hp, hp)


func roll_weapon_damage() -> int:
	return randi_range(weapon_dmg_min, weapon_dmg_max)


func use_stimpak() -> void:
	hp = minf(max_hp, hp + max_hp * 0.5)
	happiness = minf(100.0, happiness + 5.0)
	_show_bubble("+Can!")
	queue_redraw()


func use_radaway() -> void:
	radiation = maxf(0.0, radiation - 50.0)
	happiness = minf(100.0, happiness + 3.0)
	_show_bubble("Rad temiz!")
	queue_redraw()


func set_selected(sel: bool) -> void:
	_is_selected = sel
	queue_redraw()


func has_world_point(world_pos: Vector2) -> bool:
	if state == State.RIDING_ELEVATOR or state == State.ON_EXPEDITION or state == State.EXPEDITION_DEPARTING:
		return false
	var rect := Rect2(position.x - 34.0, position.y - 94.0, 68.0, 102.0)
	return rect.has_point(world_pos)


func is_actively_working_in(room: Node2D) -> bool:
	if is_visitor or assigned_room != room:
		return false
	return state == State.IDLE_IN_ROOM or state == State.FIGHTING_FIRE or state == State.CHEERING or state == State.COMBAT


func get_task_label() -> String:
	if is_visitor:
		return "Kapıda Bekliyor (İçeri Sürükle)"
	match state:
		State.DRAGGED:
			return "Taşınıyor..."
		State.WALKING_TO_ELEVATOR, State.WAITING_FOR_ELEVATOR, State.RIDING_ELEVATOR, State.WALKING_TO_ROOM:
			var rname: String = str(_pending_room.room_def.get("name", "Oda")) if _pending_room != null else "Oda"
			return "Yolda → %s" % rname
		State.FIGHTING_FIRE:
			return "Yangın Söndürüyor!"
		State.COMBAT:
			return "Baskınla Savaşıyor!"
		State.CHEERING:
			return "Seviniyor!"
		State.EXPEDITION_DEPARTING, State.ON_EXPEDITION:
			return "Çorak Yüzey Keşfinde"
		State.EXPEDITION_RETURNING:
			return "Keşiften Dönüyor"
		_:
			if assigned_room != null:
				return str(assigned_room.room_def.get("name", "Görevde"))
			return "Boşta"


func update_walk_bounds(room_node: Node2D, min_x: float, max_x: float, floor_y: float) -> void:
	assigned_room = room_node
	_min_x = min_x
	_max_x = max_x
	_floor_y = floor_y
	if state == State.IDLE_IN_ROOM or state == State.FIGHTING_FIRE or state == State.CHEERING or state == State.COMBAT:
		position.y = _floor_y
		position.x = clampf(position.x, _min_x, _max_x)
		_target_x = clampf(_target_x, _min_x, _max_x)


func begin_drag(world_pos: Vector2) -> void:
	_pre_drag_state = state
	_pre_drag_pos = position
	state = State.DRAGGED
	visible = true
	z_index = 40
	if _foam_spray != null:
		_foam_spray.emitting = false
	position = world_pos + Vector2(0.0, -22.0)
	_anim_timer = 0.0
	_anim_frame = 0
	if _sprite != null:
		_sprite.frame = 8
	queue_redraw()


func update_drag(world_pos: Vector2) -> void:
	if state == State.DRAGGED:
		position = world_pos + Vector2(0.0, -22.0)


func cancel_drag() -> void:
	state = _pre_drag_state
	position = _pre_drag_pos
	z_index = 0
	if _sprite != null:
		_sprite.frame = 0
	queue_redraw()


func command_depart_expedition(road_y: float) -> void:
	if state == State.DRAGGED:
		position = _pre_drag_pos
		z_index = 0
	if _foam_spray != null:
		_foam_spray.emitting = false
	assigned_room = null
	_pending_room = null
	current_floor = 0
	visible = true
	position = Vector2(140.0, road_y)
	_floor_y = road_y
	_target_x = -380.0
	state = State.EXPEDITION_DEPARTING
	_show_bubble("Keşfe çıkıyorum!")
	queue_redraw()


func command_return_from_expedition(road_y: float, wait_x: float) -> void:
	visible = true
	current_floor = 0
	position = Vector2(-340.0, road_y)
	_floor_y = road_y
	_target_x = wait_x
	state = State.EXPEDITION_RETURNING
	queue_redraw()


func command_move_to_room(target_room: Node2D) -> void:
	if target_room == null:
		cancel_drag()
		return

	if state == State.DRAGGED:
		position = _pre_drag_pos
		z_index = 0

	if _foam_spray != null:
		_foam_spray.emitting = false

	is_visitor = false
	visible = true
	_pending_room = target_room
	assigned_room = target_room
	var target_floor: int = int(target_room.floor_idx)
	var b: Dictionary = target_room.get_walkable_bounds()
	_min_x = float(b["min_x"])
	_max_x = float(b["max_x"])
	_floor_y = float(b["floor_y"])
	_bubble_cooldown = randf_range(10.0, 20.0)

	if current_floor == target_floor:
		state = State.WALKING_TO_ROOM
		_target_x = randf_range(_min_x, _max_x)
	else:
		state = State.WALKING_TO_ELEVATOR
		_target_x = ELEVATOR_CENTER_X
	queue_redraw()


func enter_elevator() -> void:
	state = State.RIDING_ELEVATOR
	visible = false
	if _foam_spray != null:
		_foam_spray.emitting = false
	queue_redraw()


func exit_elevator(dest_floor: int, floor_y: float) -> void:
	current_floor = dest_floor
	position = Vector2(ELEVATOR_CENTER_X, floor_y)
	visible = true
	if _pending_room != null and is_instance_valid(_pending_room):
		var b: Dictionary = _pending_room.get_walkable_bounds()
		_min_x = float(b["min_x"])
		_max_x = float(b["max_x"])
		_floor_y = float(b["floor_y"])
		_target_x = randf_range(_min_x, _max_x)
		state = State.WALKING_TO_ROOM
	else:
		state = State.IDLE_IN_ROOM
	queue_redraw()


func trigger_cheer(duration: float = 2.2) -> void:
	if is_visitor or state == State.DRAGGED or state == State.RIDING_ELEVATOR or state == State.ON_EXPEDITION:
		return
	if _foam_spray != null:
		_foam_spray.emitting = false
	state = State.CHEERING
	_cheer_timer = duration
	_anim_timer = 0.0
	_anim_frame = 0
	if _sprite != null:
		_sprite.frame = 12
	_show_bubble("Harika!")
	queue_redraw()


func set_combat_mode(in_combat: bool) -> void:
	if is_visitor or state == State.DRAGGED or state == State.ON_EXPEDITION:
		return
	if in_combat and (state == State.IDLE_IN_ROOM or state == State.CHEERING):
		state = State.COMBAT
		_anim_timer = 0.0
		_anim_frame = 0
		if _sprite != null:
			_sprite.frame = 14
		queue_redraw()
	elif not in_combat and state == State.COMBAT:
		trigger_cheer(2.0)


func play_combat_shot(target_x: float) -> void:
	if _sprite == null:
		return
	var face_left: bool = target_x < position.x
	_sprite.flip_h = face_left
	_sprite.frame = 15
	if _muzzle_fx != null:
		var dir_x: float = -1.0 if face_left else 1.0
		_muzzle_fx.position = Vector2(dir_x * 22.0, -44.0)
		_muzzle_fx.direction = Vector2(dir_x, 0.0)
		_muzzle_fx.restart()


func set_fire_mode(on_fire: bool) -> void:
	if is_visitor or state == State.DRAGGED or state == State.ON_EXPEDITION:
		return
	if on_fire and (state == State.IDLE_IN_ROOM or state == State.CHEERING):
		state = State.FIGHTING_FIRE
		var center_x: float = (_min_x + _max_x) * 0.5
		_fire_target_x = center_x
		var side: float = -1.0 if position.x <= center_x else 1.0
		_fire_spray_spot_x = clampf(center_x + side * randf_range(40.0, 62.0), _min_x, _max_x)
		_anim_timer = 0.0
		_anim_frame = 0
		queue_redraw()
	elif not on_fire and state == State.FIGHTING_FIRE:
		if _foam_spray != null:
			_foam_spray.emitting = false
		trigger_cheer(2.2)


func _should_work_in_room() -> bool:
	if assigned_room == null or not is_instance_valid(assigned_room):
		return false
	if assigned_room.has_method("is_production_room") and assigned_room.is_production_room():
		return bool(assigned_room.is_powered) and not bool(assigned_room.is_on_fire())
	return false


func _show_bubble(text: String) -> void:
	var clean: String = text.strip_edges()
	if clean.is_empty():
		return
	_bubble_text = clean
	_bubble_timer = 3.0
	queue_redraw()


func _pick_context_bubble() -> String:
	if happiness < 40.0:
		return ["Biraz yoruldum", "Su lazım...", "Açım..."][randi() % 3]
	if assigned_room != null and is_instance_valid(assigned_room):
		var rid: String = str(assigned_room.room_id)
		if rid == "power_generator":
			return ["Jeneratör stabil", "Voltaj iyi", "Kablolar sağlam"][randi() % 3]
		if rid == "water_treatment":
			return ["Su basıncı iyi", "Filtre temiz", "Akış normal"][randi() % 3]
		if rid == "hydroponics":
			return ["Bitkiler canlı", "Hasat yakın", "Işık ideal"][randi() % 3]
		if rid == "medbay":
			return ["Revir hazır", "Stimpack üretiliyor", "Her şey steril"][randi() % 3]
		if rid == "science_lab":
			return ["RadAway formülü iyi", "Deney stabil", "Radyasyon düşük"][randi() % 3]
		if rid == "vault_entrance":
			return ["Kapı güvende", "Yüzey sessiz", "Nöbetteyim"][randi() % 3]
	return ["Güvendeyiz", "Her şey yolunda", "Devam!"][randi() % 3]


func _process(delta: float) -> void:
	if _sprite == null:
		return

	if _bubble_timer > 0.0:
		_bubble_timer -= delta
		if _bubble_timer <= 0.0:
			_bubble_text = ""
			queue_redraw()
	elif not is_visitor and state == State.IDLE_IN_ROOM:
		_bubble_cooldown -= delta
		if _bubble_cooldown <= 0.0:
			_bubble_cooldown = randf_range(16.0, 30.0)
			var has_collect: bool = assigned_room != null and is_instance_valid(assigned_room) and bool(assigned_room.get("ready_to_collect"))
			if not has_collect:
				_show_bubble(_pick_context_bubble())

	match state:
		State.RIDING_ELEVATOR, State.ON_EXPEDITION:
			return

		State.DRAGGED:
			_anim_timer += delta
			if _anim_timer >= 0.13:
				_anim_timer = 0.0
				_anim_frame = (_anim_frame + 1) % 2
				_sprite.frame = 8 + _anim_frame
			return

		State.EXPEDITION_DEPARTING:
			var dx: float = _target_x - position.x
			if absf(dx) <= 6.0:
				state = State.ON_EXPEDITION
				visible = false
				expedition_departed.emit(self)
			else:
				_move_horizontal(signf(dx), TRAVEL_SPEED * 0.9, delta)

		State.EXPEDITION_RETURNING:
			var dx: float = _target_x - position.x
			if absf(dx) <= 4.0:
				position.x = _target_x
				_sprite.flip_h = false
				_tick_idle_breathe(delta)
				expedition_arrived_home.emit(self)
			else:
				_move_horizontal(signf(dx), TRAVEL_SPEED * 0.9, delta)

		State.COMBAT:
			_anim_timer += delta
			if _anim_timer >= 0.24:
				_anim_timer = 0.0
				_anim_frame = (_anim_frame + 1) % 2
				_sprite.frame = 14 + _anim_frame

		State.CHEERING:
			_cheer_timer -= delta
			_anim_timer += delta
			if _anim_timer >= 0.18:
				_anim_timer = 0.0
				_anim_frame = (_anim_frame + 1) % 2
				_sprite.frame = 12 + _anim_frame
			if _cheer_timer <= 0.0:
				state = State.IDLE_IN_ROOM
				_is_walking_local = false
				_is_working_pose = _should_work_in_room()
				_idle_timer = randf_range(1.2, 2.5)
				_sprite.frame = 0
				queue_redraw()

		State.VISITOR_APPROACHING:
			var dx: float = _visitor_wait_x - position.x
			if absf(dx) <= 3.0:
				position.x = _visitor_wait_x
				state = State.VISITOR_WAITING
				_sprite.flip_h = false
				_sprite.frame = 0
				queue_redraw()
			else:
				_move_horizontal(signf(dx), WALK_SPEED, delta)

		State.VISITOR_WAITING:
			if _visitor_waving > 0.0:
				_visitor_waving -= delta
				_anim_timer += delta
				if _anim_timer >= 0.22:
					_anim_timer = 0.0
					_anim_frame = (_anim_frame + 1) % 2
					_sprite.frame = 12 + _anim_frame
			else:
				_tick_idle_breathe(delta)
				_visitor_wave_timer -= delta
				if _visitor_wave_timer <= 0.0:
					_visitor_waving = 1.3
					_visitor_wave_timer = randf_range(4.0, 7.5)
					_sprite.flip_h = randf() < 0.25

		State.WALKING_TO_ELEVATOR:
			var dx: float = ELEVATOR_CENTER_X - position.x
			if absf(dx) <= 4.0:
				position.x = ELEVATOR_CENTER_X
				state = State.WAITING_FOR_ELEVATOR
				_sprite.frame = 0
				var dest_f: int = int(_pending_room.floor_idx) if _pending_room != null else current_floor
				elevator_requested.emit(self, current_floor, dest_f)
			else:
				_move_horizontal(signf(dx), TRAVEL_SPEED, delta)

		State.WAITING_FOR_ELEVATOR:
			_tick_idle_breathe(delta)

		State.WALKING_TO_ROOM:
			var dx: float = _target_x - position.x
			if absf(dx) <= 4.0:
				position.x = _target_x
				position.y = _floor_y
				_pending_room = null
				state = State.IDLE_IN_ROOM
				_is_walking_local = false
				_is_working_pose = _should_work_in_room()
				_idle_timer = randf_range(1.4, 3.0)
				_sprite.frame = 0
				if assigned_room != null and assigned_room.has_method("is_on_fire") and assigned_room.is_on_fire():
					set_fire_mode(true)
				queue_redraw()
			else:
				_move_horizontal(signf(dx), TRAVEL_SPEED, delta)

		State.FIGHTING_FIRE:
			var dx: float = _fire_spray_spot_x - position.x
			if absf(dx) > 6.0:
				if _foam_spray != null:
					_foam_spray.emitting = false
				_move_horizontal(signf(dx), TRAVEL_SPEED * 1.05, delta)
			else:
				var face_left: bool = _fire_target_x < position.x
				_sprite.flip_h = face_left
				_anim_timer += delta
				if _anim_timer >= 0.16:
					_anim_timer = 0.0
					_anim_frame = (_anim_frame + 1) % 2
					_sprite.frame = 10 + _anim_frame
				if _foam_spray != null:
					var dir_x: float = -1.0 if face_left else 1.0
					_foam_spray.position = Vector2(dir_x * 22.0, -44.0)
					_foam_spray.direction = Vector2(dir_x, -0.18)
					_foam_spray.emitting = true

		State.IDLE_IN_ROOM:
			if _foam_spray != null and _foam_spray.emitting:
				_foam_spray.emitting = false
			if _is_walking_local:
				var dx: float = _target_x - position.x
				if absf(dx) <= 3.0:
					position.x = _target_x
					_is_walking_local = false
					_is_working_pose = _should_work_in_room()
					_idle_timer = randf_range(2.6, 5.2) if _is_working_pose else randf_range(1.6, 3.8)
					_anim_timer = 0.0
					_anim_frame = 0
					_sprite.frame = 6 if _is_working_pose else 0
				else:
					_move_horizontal(signf(dx), WALK_SPEED, delta)
			else:
				_idle_timer -= delta
				if _is_working_pose and _should_work_in_room():
					_anim_timer += delta
					if _anim_timer >= 0.28:
						_anim_timer = 0.0
						_anim_frame = (_anim_frame + 1) % 2
						_sprite.frame = 6 + _anim_frame
						if _anim_frame == 1 and randf() < 0.28 and _work_sparks != null:
							var dir_x: float = -1.0 if _sprite.flip_h else 1.0
							_work_sparks.position = Vector2(dir_x * 20.0, -44.0)
							_work_sparks.direction = Vector2(dir_x, -0.65)
							_work_sparks.restart()
				else:
					_tick_idle_breathe(delta)

				if _idle_timer <= 0.0 and (_max_x - _min_x) > 16.0:
					_target_x = randf_range(_min_x, _max_x)
					if absf(_target_x - position.x) > 12.0:
						_is_walking_local = true
						_is_working_pose = false
						_anim_timer = 0.0
						_anim_frame = 0
					else:
						_idle_timer = randf_range(1.5, 3.0)


func _move_horizontal(dir: float, speed: float, delta: float) -> void:
	position.x += dir * speed * delta
	_sprite.flip_h = dir < 0.0
	_anim_timer += delta
	if _anim_timer >= 0.13:
		_anim_timer = 0.0
		_anim_frame = (_anim_frame + 1) % 4
		_sprite.frame = 2 + _anim_frame


func _tick_idle_breathe(delta: float) -> void:
	_anim_timer += delta
	if _anim_timer >= 0.55:
		_anim_timer = 0.0
		_anim_frame = (_anim_frame + 1) % 2
		_sprite.frame = _anim_frame


func _draw() -> void:
	var font: Font = ThemeDB.fallback_font

	if state == State.DRAGGED:
		draw_rect(Rect2(-24, -84, 48, 86), Color(0.45, 0.96, 0.58, 0.92), false, 2.0)
		draw_line(Vector2(0, 4), Vector2(0, 22), Color(0.45, 0.96, 0.58, 0.85), 2.5)
		draw_circle(Vector2(0, 24), 4.5, Color(0.45, 0.96, 0.58, 0.9))
	elif _is_selected:
		draw_rect(Rect2(-22, -84, 44, 86), Color(0.369, 0.88, 0.48, 0.95), false, 2.0)

	if is_visitor and (state == State.VISITOR_WAITING or state == State.VISITOR_APPROACHING):
		var pill := Rect2(-44, -108, 88, 20)
		draw_rect(pill, Color(0.05, 0.08, 0.07, 0.92), true)
		draw_rect(pill, Color(0.95, 0.72, 0.43, 0.95), false, 1.5)
		draw_string(font, Vector2(-40, -94), "YENİ SAKİN", HORIZONTAL_ALIGNMENT_CENTER, 80, 11, Color(0.96, 0.78, 0.44, 1.0))
	elif not _bubble_text.strip_edges().is_empty():
		var room_has_collect: bool = assigned_room != null and is_instance_valid(assigned_room) and bool(assigned_room.get("ready_to_collect"))
		if not room_has_collect:
			var ts: Vector2 = font.get_string_size(_bubble_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
			var bw: float = maxf(64.0, ts.x + 14.0)
			var rect := Rect2(-bw * 0.5, -110.0, bw, 20.0)
			draw_rect(rect, Color(0.05, 0.08, 0.07, 0.90), true)
			draw_rect(rect, Color(0.32, 0.84, 0.46, 0.88), false, 1.5)
			draw_string(font, Vector2(rect.position.x, rect.position.y + 14.0), _bubble_text, HORIZONTAL_ALIGNMENT_CENTER, bw, 11, Color(0.88, 0.98, 0.90, 1.0))

	if state == State.FIGHTING_FIRE or state == State.COMBAT:
		var ratio: float = clampf(hp / maxf(1.0, max_hp), 0.0, 1.0)
		draw_rect(Rect2(-18, -92, 36, 5), Color(0.1, 0.08, 0.08, 0.9), true)
		draw_rect(Rect2(-17, -91, 34.0 * ratio, 3), Color(0.37, 0.82, 0.44, 1.0), true)
