extends Node2D
class_name PixelDweller

## 16x28 pixel-art vault survivor with 2-frame idle breathe + 4-frame walk cycle.

const PIXEL_SCALE: float = 3.0
const WALK_SPEED: float = 34.0

var dweller_name: String = "Sakin"
var variant_index: int = 0
var assigned_room: Node2D = null

var _sprite: Sprite2D
var _min_x: float = 0.0
var _max_x: float = 100.0
var _floor_y: float = 0.0

var _is_walking: bool = false
var _target_x: float = 0.0
var _idle_timer: float = 1.5
var _anim_timer: float = 0.0
var _anim_frame: int = 0


func setup(p_name: String, p_variant: int, room_node: Node2D, min_x: float, max_x: float, floor_y: float) -> void:
	dweller_name = p_name
	variant_index = p_variant % 3
	assigned_room = room_node
	_min_x = min_x
	_max_x = max_x
	_floor_y = floor_y

	if _sprite == null:
		_sprite = Sprite2D.new()
		_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		_sprite.hframes = 6
		_sprite.vframes = 1
		_sprite.scale = Vector2(PIXEL_SCALE, PIXEL_SCALE)
		# Feet sit cleanly on the room's metal walkway
		_sprite.position = Vector2(0.0, -14.0 * PIXEL_SCALE)
		add_child(_sprite)

	var tex_path: String = "res://assets/sprites/dweller_sheet_%d.png" % variant_index
	_sprite.texture = load(tex_path)
	position = Vector2(randf_range(_min_x, _max_x), _floor_y)
	_target_x = position.x
	_idle_timer = randf_range(0.8, 2.6)
	_is_walking = false
	_anim_frame = 0
	_sprite.frame = 0


func update_walk_bounds(room_node: Node2D, min_x: float, max_x: float, floor_y: float) -> void:
	assigned_room = room_node
	_min_x = min_x
	_max_x = max_x
	_floor_y = floor_y
	position.y = _floor_y
	position.x = clampf(position.x, _min_x, _max_x)
	_target_x = clampf(_target_x, _min_x, _max_x)


func _process(delta: float) -> void:
	if _sprite == null:
		return

	if _is_walking:
		var dx: float = _target_x - position.x
		if absf(dx) <= 3.0:
			position.x = _target_x
			_is_walking = false
			_idle_timer = randf_range(1.6, 4.2)
			_anim_timer = 0.0
			_anim_frame = 0
			_sprite.frame = 0
		else:
			var dir: float = signf(dx)
			position.x += dir * WALK_SPEED * delta
			_sprite.flip_h = dir < 0.0
			_anim_timer += delta
			if _anim_timer >= 0.16:
				_anim_timer = 0.0
				_anim_frame = (_anim_frame + 1) % 4
				_sprite.frame = 2 + _anim_frame
	else:
		_idle_timer -= delta
		_anim_timer += delta
		if _anim_timer >= 0.55:
			_anim_timer = 0.0
			_anim_frame = (_anim_frame + 1) % 2
			_sprite.frame = _anim_frame

		if _idle_timer <= 0.0 and (_max_x - _min_x) > 16.0:
			_target_x = randf_range(_min_x, _max_x)
			if absf(_target_x - position.x) > 10.0:
				_is_walking = true
				_anim_timer = 0.0
				_anim_frame = 0
			else:
				_idle_timer = randf_range(1.2, 2.5)
