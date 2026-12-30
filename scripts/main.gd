extends Node2D

## Main controller wiring VaultManager, VaultCamera (tap + 0.25s dweller drag + dynamic bottom clamp), and HUD.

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

	_vault_manager.vault_state_changed.connect(func(state: Dictionary):
		_hud.update_state(state)
		var deepest: int = int(state.get("deepest_floor", 1))
		var dyn_bottom: float = VaultManager.GRID_ORIGIN_Y + float(deepest + 3) * VaultManager.FLOOR_HEIGHT
		_camera.set_dynamic_bottom(dyn_bottom)
	)
	_vault_manager.room_selected.connect(_hud.show_room_inspector)
	_vault_manager.dweller_selected.connect(_hud.show_dweller_card)
	_vault_manager.build_mode_changed.connect(_hud.set_active_build_mode)
	_vault_manager.feedback_message.connect(_hud.show_toast)
	_vault_manager.empty_space_tapped.connect(_hud.close_overlays)
	_vault_manager.resource_collected.connect(func(world_pos: Vector2, res_key: String):
		var screen_pos: Vector2 = get_viewport().get_canvas_transform() * world_pos
		_hud.play_collect_flight(screen_pos, res_key)
	)
	_vault_manager.expedition_setup_requested.connect(_hud.open_expedition_setup)

	_hud.build_room_chosen.connect(_vault_manager.set_build_mode)
	_hud.build_cancelled.connect(_vault_manager.cancel_build_mode)
	_hud.upgrade_requested.connect(_vault_manager.upgrade_selected_room)
	_hud.rush_requested.connect(_vault_manager.rush_selected_room)
	_hud.demolish_requested.connect(_vault_manager.demolish_selected_room)
	_hud.world_selection_cleared.connect(_vault_manager.clear_selection)
	_hud.equip_weapon_requested.connect(_vault_manager.cycle_dweller_weapon)
	_hud.equip_outfit_requested.connect(_vault_manager.cycle_dweller_outfit)
	_hud.use_stimpak_requested.connect(_vault_manager.use_stimpak_on)
	_hud.use_radaway_requested.connect(_vault_manager.use_radaway_on)
	_hud.start_expedition_requested.connect(_vault_manager.start_expedition)
	_hud.recall_expedition_requested.connect(_vault_manager.recall_expedition)
	_hud.collect_expedition_requested.connect(_vault_manager.collect_expedition)
	_hud.dweller_focus_requested.connect(func(d: PixelDweller):
		if d != null and is_instance_valid(d):
			_camera.focus_on(d.global_position)
			_vault_manager.select_dweller_from_ui(d)
	)

	_vault_manager._emit_state()
