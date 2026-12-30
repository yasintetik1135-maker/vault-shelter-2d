extends Camera2D

## 2D Vault Cutaway Camera (Phase 2)
## Supports 1-finger pan, 2-finger pinch-to-zoom, 15px tap filter,
## and smart 0.25s hold-to-drag for Dwellers (locks pan cleanly without conflict).

signal world_tapped(world_pos: Vector2)
signal dweller_drag_started(dweller: Node2D, world_pos: Vector2)
signal dweller_drag_moved(world_pos: Vector2)
signal dweller_drag_ended(world_pos: Vector2)

const TAP_DRAG_THRESHOLD_PX: float = 15.0
const HOLD_DRAG_SECONDS: float = 0.25

@export var min_zoom: float = 0.50
@export var max_zoom: float = 2.00
@export var zoom_smoothness: float = 12.0
@export var pan_smoothness: float = 16.0
@export var wheel_zoom_step: float = 0.14
@export var world_bounds: Rect2 = Rect2(-420.0, 20.0, 2120.0, 1980.0)

var dweller_hit_test: Callable = Callable()

var _touch_points: Dictionary = {}
var _prev_pinch_distance: float = 0.0
var _is_mouse_dragging: bool = false
var _target_position: Vector2 = Vector2.ZERO
var _target_zoom: float = 0.92

var _tap_start_pos: Vector2 = Vector2.ZERO
var _tap_max_dist: float = 0.0
var _tap_invalidated: bool = false
var _mouse_start_pos: Vector2 = Vector2.ZERO
var _mouse_max_dist: float = 0.0

var _hold_candidate: Node2D = null
var _hold_elapsed: float = 0.0
var _hold_screen_pos: Vector2 = Vector2.ZERO
var _is_dragging_dweller: bool = false
var _suppress_tap_until_ms: int = 0


func _ready() -> void:
	_target_position = global_position
	_target_zoom = clampf(zoom.x, min_zoom, max_zoom)
	zoom = Vector2(_target_zoom, _target_zoom)
	_clamp_target_position()
	global_position = _target_position


func focus_on(world_pos: Vector2) -> void:
	_target_position = world_pos
	_target_zoom = clampf(maxf(_target_zoom, 1.05), min_zoom, max_zoom)
	_clamp_target_position()


func set_dynamic_bottom(bottom_y: float) -> void:
	var clamped_bottom: float = clampf(bottom_y, 920.0, 2060.0)
	world_bounds.size.y = maxf(680.0, clamped_bottom - world_bounds.position.y)
	_clamp_target_position()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_handle_screen_touch(event)
	elif event is InputEventScreenDrag:
		_handle_screen_drag(event)
	elif event is InputEventMouseButton:
		_handle_mouse_button(event)
	elif event is InputEventMouseMotion:
		_handle_mouse_motion(event)


func _process(delta: float) -> void:
	# Check 0.25s hold threshold to lock camera pan and start Dweller drag
	if _hold_candidate != null and not _is_dragging_dweller:
		_hold_elapsed += delta
		if _hold_elapsed >= HOLD_DRAG_SECONDS:
			_is_dragging_dweller = true
			_is_mouse_dragging = false
			_tap_invalidated = true
			dweller_drag_started.emit(_hold_candidate, _screen_to_world(_hold_screen_pos))

	var zoom_weight: float = 1.0 - exp(-zoom_smoothness * delta)
	var pan_weight: float = 1.0 - exp(-pan_smoothness * delta)

	var current_z: float = lerpf(zoom.x, _target_zoom, zoom_weight)
	zoom = Vector2(current_z, current_z)

	_clamp_target_position()
	global_position = global_position.lerp(_target_position, pan_weight)


func _try_pick_dweller(screen_pos: Vector2) -> Node2D:
	if not dweller_hit_test.is_valid():
		return null
	var res: Variant = dweller_hit_test.call(_screen_to_world(screen_pos))
	if res is Node2D:
		return res
	return null


func _cancel_hold() -> void:
	_hold_candidate = null
	_hold_elapsed = 0.0


func _emit_world_tap(screen_pos: Vector2) -> void:
	if Time.get_ticks_msec() < _suppress_tap_until_ms:
		return
	get_viewport().set_input_as_handled()
	world_tapped.emit(_screen_to_world(screen_pos))


func _handle_screen_touch(event: InputEventScreenTouch) -> void:
	if event.pressed:
		_touch_points[event.index] = event.position
		if _touch_points.size() == 1:
			_tap_start_pos = event.position
			_tap_max_dist = 0.0
			_tap_invalidated = false
			_hold_screen_pos = event.position
			_hold_elapsed = 0.0
			_hold_candidate = _try_pick_dweller(event.position)
		else:
			_tap_invalidated = true
			if _is_dragging_dweller:
				_is_dragging_dweller = false
				_suppress_tap_until_ms = Time.get_ticks_msec() + 200
				dweller_drag_ended.emit(Vector2(-99999.0, -99999.0))
			_cancel_hold()
			if _touch_points.size() == 2:
				_prev_pinch_distance = _get_pinch_distance()
	else:
		_touch_points.erase(event.index)
		if _touch_points.size() < 2:
			_prev_pinch_distance = 0.0
		if _touch_points.is_empty():
			if _is_dragging_dweller:
				_is_dragging_dweller = false
				_cancel_hold()
				_suppress_tap_until_ms = Time.get_ticks_msec() + 200
				get_viewport().set_input_as_handled()
				dweller_drag_ended.emit(_screen_to_world(event.position))
			else:
				_cancel_hold()
				if not _tap_invalidated and _tap_max_dist <= TAP_DRAG_THRESHOLD_PX:
					_emit_world_tap(event.position)


func _handle_screen_drag(event: InputEventScreenDrag) -> void:
	_touch_points[event.index] = event.position

	if _is_dragging_dweller:
		_hold_screen_pos = event.position
		dweller_drag_moved.emit(_screen_to_world(event.position))
		return

	if _touch_points.size() == 1:
		var dist: float = event.position.distance_to(_tap_start_pos)
		_tap_max_dist = maxf(_tap_max_dist, dist)
		_hold_screen_pos = event.position
		if _tap_max_dist > TAP_DRAG_THRESHOLD_PX:
			_tap_invalidated = true
			_cancel_hold()
		_target_position -= event.relative / _target_zoom
		_clamp_target_position()
	elif _touch_points.size() >= 2:
		_tap_invalidated = true
		_cancel_hold()
		var new_dist: float = _get_pinch_distance()
		if _prev_pinch_distance > 8.0 and new_dist > 8.0:
			var pinch_ratio: float = new_dist / _prev_pinch_distance
			var midpoint: Vector2 = _get_pinch_midpoint()
			_apply_zoom_at_screen_point(_target_zoom * pinch_ratio, midpoint)
		_prev_pinch_distance = new_dist


func _handle_mouse_button(event: InputEventMouseButton) -> void:
	if event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_is_mouse_dragging = true
			_mouse_start_pos = event.position
			_mouse_max_dist = 0.0
			_hold_screen_pos = event.position
			_hold_elapsed = 0.0
			_hold_candidate = _try_pick_dweller(event.position)
		else:
			_is_mouse_dragging = false
			if _is_dragging_dweller:
				_is_dragging_dweller = false
				_cancel_hold()
				_suppress_tap_until_ms = Time.get_ticks_msec() + 200
				get_viewport().set_input_as_handled()
				dweller_drag_ended.emit(_screen_to_world(event.position))
			else:
				_cancel_hold()
				if _mouse_max_dist <= TAP_DRAG_THRESHOLD_PX:
					_emit_world_tap(event.position)
	elif event.button_index == MOUSE_BUTTON_MIDDLE:
		_is_mouse_dragging = event.pressed
	elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_UP:
		_apply_zoom_at_screen_point(_target_zoom * (1.0 + wheel_zoom_step), event.position)
	elif event.pressed and event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
		_apply_zoom_at_screen_point(_target_zoom * (1.0 - wheel_zoom_step), event.position)


func _handle_mouse_motion(event: InputEventMouseMotion) -> void:
	if _is_dragging_dweller:
		_hold_screen_pos = event.position
		dweller_drag_moved.emit(_screen_to_world(event.position))
		return

	if _is_mouse_dragging:
		_mouse_max_dist = maxf(_mouse_max_dist, event.position.distance_to(_mouse_start_pos))
		_hold_screen_pos = event.position
		if _mouse_max_dist > TAP_DRAG_THRESHOLD_PX:
			_cancel_hold()
		_target_position -= event.relative / _target_zoom
		_clamp_target_position()


func _screen_to_world(screen_pos: Vector2) -> Vector2:
	return get_canvas_transform().affine_inverse() * screen_pos


func _apply_zoom_at_screen_point(new_zoom_value: float, screen_point: Vector2) -> void:
	var clamped_zoom: float = clampf(new_zoom_value, min_zoom, max_zoom)
	if is_equal_approx(clamped_zoom, _target_zoom):
		return

	var viewport_size: Vector2 = get_viewport_rect().size
	var screen_offset: Vector2 = screen_point - (viewport_size * 0.5)
	var world_before: Vector2 = _target_position + screen_offset / _target_zoom
	_target_zoom = clamped_zoom
	var world_after: Vector2 = _target_position + screen_offset / _target_zoom
	_target_position += (world_before - world_after)
	_clamp_target_position()


func _get_pinch_distance() -> float:
	var pts: Array = _touch_points.values()
	if pts.size() < 2:
		return 0.0
	return (pts[0] as Vector2).distance_to(pts[1] as Vector2)


func _get_pinch_midpoint() -> Vector2:
	var pts: Array = _touch_points.values()
	if pts.size() < 2:
		return get_viewport_rect().size * 0.5
	return ((pts[0] as Vector2) + (pts[1] as Vector2)) * 0.5


func _clamp_target_position() -> void:
	var vp_size: Vector2 = get_viewport_rect().size
	if vp_size.x <= 0.0 or vp_size.y <= 0.0:
		return

	var half_view: Vector2 = (vp_size * 0.5) / _target_zoom
	var min_x: float = world_bounds.position.x + half_view.x
	var max_x: float = world_bounds.end.x - half_view.x
	var min_y: float = world_bounds.position.y + half_view.y
	var max_y: float = world_bounds.end.y - half_view.y

	if min_x > max_x:
		_target_position.x = world_bounds.get_center().x
	else:
		_target_position.x = clampf(_target_position.x, min_x, max_x)

	if min_y > max_y:
		_target_position.y = world_bounds.get_center().y
	else:
		_target_position.y = clampf(_target_position.y, min_y, max_y)
