extends Node2D
class_name PixelDweller

## Phase 2 Pixel-Art Vault Survivor (16x28 @ 3x scale).
## Features 5 stats (S/P/A/E/L), vitals (HP/Rad/Happiness), elevator pathfinding,
## fire-fighting mode, wasteland visitor arrival, and drag-and-drop support.

signal elevator_requested(dweller: PixelDweller, from_floor: int, to_floor: int)

enum State {
	IDLE_IN_ROOM,
	WALKING_TO_ELEVATOR,
	WAITING_FOR_ELEVATOR,
	RIDING_ELEVATOR,
	WALKING_TO_ROOM,
	FIGHTING_FIRE,
	VISITOR_APPROACHING,
	VISITOR_WAITING,
	DRAGGED,
}

const PIXEL_SCALE: float = 3.0
const WALK_SPEED: float = 42.0
const TRAVEL_SPEED: float = 82.0
const ELEVATOR_CENTER_X: float = 640.0

var dweller_name: String = "Sakin"
var variant_index: int = 0
var stats: Dictionary = {"S": 3, "P": 3, "A": 3, "E": 3, "L": 3}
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
var _visitor_wait_x: float = 62.0

var _sprite: Sprite2D
var _min_x: float = 0.0
var _max_x: float = 100.0
var _floor_y: float = 620.0

var _is_walking_local: bool = false
var _target_x: float = 0.0
var _idle_timer: float = 1.5
var _anim_timer: float = 0.0
var _anim_frame: int = 0
var _is_selected: bool = false


func setup(p_name: String, p_variant: int, p_stats: Dictionary, room_node: Node2D, min_x: float, max_x: float, floor_y: float, floor_idx: int) -> void:
	dweller_name = p_name
	variant_index = p_variant % 5
	stats = p_stats.duplicate()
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

	_ensure_sprite()
	position = Vector2(randf_range(_min_x, _max_x), _floor_y)
	_target_x = position.x
	_idle_timer = randf_range(0.6, 2.2)
	_is_walking_local = false
	queue_redraw()


func setup_as_visitor(p_name: String, p_variant: int, p_stats: Dictionary, spawn_x: float, wait_x: float, road_y: float) -> void:
	dweller_name = p_name
	variant_index = p_variant % 5
	stats = p_stats.duplicate()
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

	_ensure_sprite()
	position = Vector2(spawn_x, road_y)
	_target_x = wait_x
	queue_redraw()


func _ensure_sprite() -> void:
	if _sprite == null:
		_sprite = Sprite2D.new()
		_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_sprite.hframes = 6
		_sprite.vframes = 1
		_sprite.scale = Vector2(PIXEL_SCALE, PIXEL_SCALE)
		_sprite.position = Vector2(0.0, -14.0 * PIXEL_SCALE)
		add_child(_sprite)
	_sprite.texture = load("res://assets/sprites/dweller_sheet_%d.png" % variant_index)
	_sprite.frame = 0


func get_stat(key: String) -> int:
	return int(stats.get(key, 2))


func set_selected(sel: bool) -> void:
	_is_selected = sel
	queue_redraw()


func has_world_point(world_pos: Vector2) -> bool:
	if state == State.RIDING_ELEVATOR:
		return false
	# Generous mobile touch rect centered on dweller body
	var rect := Rect2(position.x - 34.0, position.y - 94.0, 68.0, 102.0)
	return rect.has_point(world_pos)


func is_actively_working_in(room: Node2D) -> bool:
	if is_visitor or assigned_room != room:
		return false
	return state == State.IDLE_IN_ROOM or state == State.FIGHTING_FIRE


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
		_:
			if assigned_room != null:
				return str(assigned_room.room_def.get("name", "Görevde"))
			return "Boşta"


func update_walk_bounds(room_node: Node2D, min_x: float, max_x: float, floor_y: float) -> void:
	assigned_room = room_node
	_min_x = min_x
	_max_x = max_x
	_floor_y = floor_y
	if state == State.IDLE_IN_ROOM or state == State.FIGHTING_FIRE:
		position.y = _floor_y
		position.x = clampf(position.x, _min_x, _max_x)
		_target_x = clampf(_target_x, _min_x, _max_x)


func begin_drag(world_pos: Vector2) -> void:
	_pre_drag_state = state
	_pre_drag_pos = position
	state = State.DRAGGED
	visible = true
	z_index = 40
	position = world_pos + Vector2(0.0, -18.0)
	if _sprite != null:
		_sprite.frame = 0
	queue_redraw()


func update_drag(world_pos: Vector2) -> void:
	if state == State.DRAGGED:
		position = world_pos + Vector2(0.0, -18.0)


func cancel_drag() -> void:
	state = _pre_drag_state
	position = _pre_drag_pos
	z_index = 0
	queue_redraw()


func command_move_to_room(target_room: Node2D) -> void:
	if target_room == null:
		cancel_drag()
		return

	# Snap back to original walkable position before starting real walk (NO teleporting!)
	if state == State.DRAGGED:
		position = _pre_drag_pos
		z_index = 0

	is_visitor = false
	_pending_room = target_room
	assigned_room = target_room
	var target_floor: int = int(target_room.floor_idx)
	var b: Dictionary = target_room.get_walkable_bounds()
	_min_x = float(b["min_x"])
	_max_x = float(b["max_x"])
	_floor_y = float(b["floor_y"])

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


func set_fire_mode(on_fire: bool) -> void:
	if is_visitor or state == State.DRAGGED:
		return
	if on_fire and state == State.IDLE_IN_ROOM:
		state = State.FIGHTING_FIRE
		_target_x = randf_range(_min_x, _max_x)
		queue_redraw()
	elif not on_fire and state == State.FIGHTING_FIRE:
		state = State.IDLE_IN_ROOM
		_is_walking_local = false
		_idle_timer = 1.0
		queue_redraw()


func _process(delta: float) -> void:
	if _sprite == null:
		return

	match state:
		State.DRAGGED, State.RIDING_ELEVATOR:
			return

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
			_tick_idle_breathe(delta)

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
				_idle_timer = randf_range(1.0, 2.5)
				_sprite.frame = 0
				if assigned_room != null and assigned_room.has_method("is_on_fire") and assigned_room.is_on_fire():
					state = State.FIGHTING_FIRE
				queue_redraw()
			else:
				_move_horizontal(signf(dx), TRAVEL_SPEED, delta)

		State.FIGHTING_FIRE:
			var dx: float = _target_x - position.x
			if absf(dx) <= 4.0:
				_target_x = randf_range(_min_x, _max_x)
			else:
				_move_horizontal(signf(dx), TRAVEL_SPEED * 0.85, delta)

		State.IDLE_IN_ROOM:
			if _is_walking_local:
				var dx: float = _target_x - position.x
				if absf(dx) <= 3.0:
					position.x = _target_x
					_is_walking_local = false
					_idle_timer = randf_range(1.6, 4.2)
					_anim_timer = 0.0
					_anim_frame = 0
					_sprite.frame = 0
				else:
					_move_horizontal(signf(dx), WALK_SPEED, delta)
			else:
				_idle_timer -= delta
				_tick_idle_breathe(delta)
				if _idle_timer <= 0.0 and (_max_x - _min_x) > 16.0:
					_target_x = randf_range(_min_x, _max_x)
					if absf(_target_x - position.x) > 10.0:
						_is_walking_local = true
						_anim_timer = 0.0
						_anim_frame = 0
					else:
						_idle_timer = randf_range(1.2, 2.5)


func _move_horizontal(dir: float, speed: float, delta: float) -> void:
	position.x += dir * speed * delta
	_sprite.flip_h = dir < 0.0
	_anim_timer += delta
	if _anim_timer >= 0.14:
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
		# Subtle amber drag ring & ground indicator
		draw_rect(Rect2(-24, -84, 48, 86), Color(0.949, 0.714, 0.427, 0.9), false, 2.0)
	elif _is_selected:
		draw_rect(Rect2(-22, -84, 44, 86), Color(0.369, 0.639, 0.408, 0.95), false, 2.0)

	if is_visitor and (state == State.VISITOR_WAITING or state == State.VISITOR_APPROACHING):
		var pill := Rect2(-42, -108, 84, 20)
		draw_rect(pill, Color(0.08, 0.10, 0.13, 0.92), true)
		draw_rect(pill, Color(0.949, 0.714, 0.427, 0.95), false, 1.5)
		draw_string(font, Vector2(-36, -94), "YENİ SAKİN", HORIZONTAL_ALIGNMENT_CENTER, 72, 11, Color(0.949, 0.714, 0.427, 1.0))

	if state == State.FIGHTING_FIRE:
		# Compact HP bar while fighting fire
		var ratio: float = clampf(hp / maxf(1.0, max_hp), 0.0, 1.0)
		draw_rect(Rect2(-18, -92, 36, 5), Color(0.1, 0.08, 0.08, 0.9), true)
		draw_rect(Rect2(-17, -91, 34.0 * ratio, 3), Color(0.37, 0.72, 0.42, 1.0), true)
