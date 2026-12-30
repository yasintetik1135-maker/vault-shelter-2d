extends Node2D

## Main Phase 2 controller wiring VaultManager, VaultCamera (tap + 0.25s dweller drag), and HUD.

@onready var _vault_manager: VaultManager = $VaultWorld/VaultManager
@onready var _camera: Camera2D = $VaultCamera
@onready var _hud: CanvasLayer = $HUD


func _ready() -> void:
	_hud.bind_vault_manager(_vault_manager)

	_camera.dweller_hit_test = _vault_manager.find_dweller_at
	_camera.world_tapped.connect(_vault_manager.handle_world_tap)
	_camera.dweller_drag_started.connect(_vault_manager.on_dweller_drag_started)
	_camera.dweller_drag_moved.connect(_vault_manager.on_dweller_drag_moved)
	_camera.dweller_drag_ended.connect(_vault_manager.on_dweller_drag_ended)

	_vault_manager.vault_state_changed.connect(_hud.update_state)
	_vault_manager.room_selected.connect(_hud.show_room_inspector)
	_vault_manager.dweller_selected.connect(_hud.show_dweller_card)
	_vault_manager.build_mode_changed.connect(_hud.set_active_build_mode)
	_vault_manager.feedback_message.connect(_hud.show_toast)
	_vault_manager.empty_space_tapped.connect(_hud.close_overlays)
	_vault_manager.resource_collected.connect(func(world_pos: Vector2, res_key: String):
		var screen_pos: Vector2 = get_viewport().get_canvas_transform() * world_pos
		_hud.play_collect_flight(screen_pos, res_key)
	)

	_hud.build_room_chosen.connect(_vault_manager.set_build_mode)
	_hud.build_cancelled.connect(_vault_manager.cancel_build_mode)
	_hud.upgrade_requested.connect(_vault_manager.upgrade_selected_room)
	_hud.rush_requested.connect(_vault_manager.rush_selected_room)
	_hud.demolish_requested.connect(_vault_manager.demolish_selected_room)
	_hud.inspector_closed.connect(func(): _vault_manager.handle_world_tap(Vector2(-99999, -99999)))
	_hud.dweller_focus_requested.connect(func(d: PixelDweller):
		if d != null and is_instance_valid(d):
			_camera.focus_on(d.global_position)
			_vault_manager.select_dweller_from_ui(d)
	)

	_vault_manager._emit_state()
