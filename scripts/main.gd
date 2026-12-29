extends Node2D

## Main Phase 1 controller wiring VaultManager, VaultCamera, and dark-metal pixel HUD.

@onready var _vault_manager: VaultManager = $VaultWorld/VaultManager
@onready var _camera: Camera2D = $VaultCamera
@onready var _hud: CanvasLayer = $HUD


func _ready() -> void:
	_hud.bind_vault_manager(_vault_manager)

	_camera.world_tapped.connect(_vault_manager.handle_world_tap)

	_vault_manager.vault_state_changed.connect(_hud.update_state)
	_vault_manager.room_selected.connect(_hud.show_room_inspector)
	_vault_manager.build_mode_changed.connect(_hud.set_active_build_mode)
	_vault_manager.feedback_message.connect(_hud.show_toast)
	_vault_manager.empty_space_tapped.connect(_hud.close_overlays)

	_hud.build_room_chosen.connect(_vault_manager.set_build_mode)
	_hud.build_cancelled.connect(_vault_manager.cancel_build_mode)
	_hud.upgrade_requested.connect(_vault_manager.upgrade_selected_room)
	_hud.demolish_requested.connect(_vault_manager.demolish_selected_room)
	_hud.inspector_closed.connect(func(): _vault_manager.handle_world_tap(Vector2(-99999, -99999)))

	# Trigger initial HUD sync after signals are connected
	_vault_manager._emit_state()
