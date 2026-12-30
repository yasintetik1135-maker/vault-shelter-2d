extends Node2D
class_name RaiderUnit

## Wasteland Raider enemy unit (16x28 @ 3x, 8-frame raider_sheet.png).
## Charges the Vault Blast Door, breaches into Floor 0 rooms, and battles vault defenders.

enum State {
	CHARGING_DOOR,
	ATTACKING_DOOR,
	MOVING_TO_ROOM,
	FIGHTING_IN_ROOM,
	DEAD,
}

const PIXEL_SCALE: float = 3.0
const CHARGE_SPEED: float = 78.0

var max_hp: float = 65.0
var hp: float = 65.0
var state: State = State.CHARGING_DOOR
var current_room: Node2D = null

var _sprite: Sprite2D
var _muzzle_fx: CPUParticles2D
var _target_x: float = 72.0
var _anim_timer: float = 0.0
var _anim_frame: int = 0
var _attack_timer: float = 0.0


func setup(spawn_x: float, door_stop_x: float, floor_y: float, p_hp: float = 65.0) -> void:
	max_hp = p_hp
	hp = p_hp
	_target_x = door_stop_x
	position = Vector2(spawn_x, floor_y)
	state = State.CHARGING_DOOR

	_sprite = Sprite2D.new()
	_sprite.texture = load("res://assets/sprites/raider_sheet.png")
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.hframes = 8
	_sprite.vframes = 1
	_sprite.scale = Vector2(PIXEL_SCALE, PIXEL_SCALE)
	_sprite.position = Vector2(0.0, -14.0 * PIXEL_SCALE)
	add_child(_sprite)

	_muzzle_fx = CPUParticles2D.new()
	_muzzle_fx.emitting = false
	_muzzle_fx.one_shot = true
	_muzzle_fx.explosiveness = 0.9
	_muzzle_fx.amount = 6
	_muzzle_fx.lifetime = 0.18
	_muzzle_fx.spread = 28.0
	_muzzle_fx.gravity = Vector2.ZERO
	_muzzle_fx.initial_velocity_min = 60.0
	_muzzle_fx.initial_velocity_max = 120.0
	_muzzle_fx.scale_amount_min = 2.5
	_muzzle_fx.scale_amount_max = 4.5
	_muzzle_fx.color = Color(1.0, 0.78, 0.32, 0.95)
	_muzzle_fx.position = Vector2(22.0, -44.0)
	add_child(_muzzle_fx)
	queue_redraw()


func command_invade_room(room: Node2D) -> void:
	current_room = room
	var b: Dictionary = room.get_walkable_bounds()
	_target_x = randf_range(float(b["min_x"]) + 10.0, float(b["max_x"]) - 10.0)
	position.y = float(b["floor_y"])
	state = State.MOVING_TO_ROOM


func take_damage(amount: float) -> bool:
	if state == State.DEAD:
		return false
	hp = maxf(0.0, hp - amount)
	queue_redraw()
	if hp <= 0.0:
		state = State.DEAD
		return true
	return false


func fire_visual(target_x: float) -> void:
	if _sprite == null:
		return
	var face_left: bool = target_x < position.x
	_sprite.flip_h = face_left
	_sprite.frame = 7
	if _muzzle_fx != null:
		var dir_x: float = -1.0 if face_left else 1.0
		_muzzle_fx.position = Vector2(dir_x * 22.0, -44.0)
		_muzzle_fx.direction = Vector2(dir_x, 0.0)
		_muzzle_fx.restart()


func _process(delta: float) -> void:
	if state == State.DEAD or _sprite == null:
		return

	match state:
		State.CHARGING_DOOR:
			var dx: float = _target_x - position.x
			if absf(dx) <= 4.0:
				position.x = _target_x
				state = State.ATTACKING_DOOR
				_sprite.flip_h = false
				_sprite.frame = 6
			else:
				_walk(signf(dx), delta)

		State.ATTACKING_DOOR:
			_anim_timer += delta
			if _anim_timer >= 0.24:
				_anim_timer = 0.0
				_anim_frame = (_anim_frame + 1) % 2
				_sprite.frame = 6 + _anim_frame
				if _anim_frame == 1:
					fire_visual(position.x + 80.0)

		State.MOVING_TO_ROOM:
			var dx: float = _target_x - position.x
			if absf(dx) <= 5.0:
				position.x = _target_x
				state = State.FIGHTING_IN_ROOM
				_sprite.frame = 6
			else:
				_walk(signf(dx), delta)

		State.FIGHTING_IN_ROOM:
			_anim_timer += delta
			if _anim_timer >= 0.28:
				_anim_timer = 0.0
				_anim_frame = (_anim_frame + 1) % 2
				_sprite.frame = 6 + _anim_frame


func _walk(dir: float, delta: float) -> void:
	position.x += dir * CHARGE_SPEED * delta
	_sprite.flip_h = dir < 0.0
	_anim_timer += delta
	if _anim_timer >= 0.13:
		_anim_timer = 0.0
		_anim_frame = (_anim_frame + 1) % 4
		_sprite.frame = 2 + _anim_frame


func _draw() -> void:
	if state == State.DEAD:
		return
	var ratio: float = clampf(hp / maxf(1.0, max_hp), 0.0, 1.0)
	draw_rect(Rect2(-18, -92, 36, 5), Color(0.10, 0.04, 0.04, 0.92), true)
	draw_rect(Rect2(-17, -91, 34.0 * ratio, 3), Color(0.92, 0.26, 0.22, 1.0), true)
