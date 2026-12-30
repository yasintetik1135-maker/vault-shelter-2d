extends CanvasLayer

## Fallout Shelter / Retro Green Terminal HUD (v0.4.0-phase3-expedition).
## Central UIState machine + Inventory, Equipment/Med 1-tap Dweller Card, and Wasteland Expedition modals.

signal build_room_chosen(room_id: String)
signal build_cancelled()
signal upgrade_requested()
signal rush_requested()
signal demolish_requested()
signal world_selection_cleared()
signal dweller_focus_requested(dweller: PixelDweller)
signal equip_weapon_requested(dweller: PixelDweller)
signal equip_outfit_requested(dweller: PixelDweller)
signal use_stimpak_requested(dweller: PixelDweller)
signal use_radaway_requested(dweller: PixelDweller)
signal start_expedition_requested(dweller: PixelDweller, stim_count: int, rad_count: int)
signal recall_expedition_requested(exp_idx: int)
signal collect_expedition_requested(exp_idx: int)

enum UIState {
	NONE,
	ROOM_PANEL,
	DWELLER_PANEL,
	BUILD_MENU,
	BUILD_PLACEMENT,
	TERMINAL,
	DWELLER_LIST,
	INVENTORY,
	EXPEDITION_SETUP,
	EXPEDITION_LOG,
}

@onready var _safe_margin: MarginContainer = $SafeAreaMargin
@onready var _dweller_badge_btn: Button = %DwellerBadgeBtn
@onready var _expedition_badge_btn: Button = %ExpeditionBadgeBtn
@onready var _dwellers_label: Label = %DwellersValue
@onready var _happiness_label: Label = %HappinessValue

@onready var _energy_bar: ProgressBar = %EnergyBar
@onready var _energy_notch: ColorRect = %EnergyNotch
@onready var _energy_label: Label = %EnergyValue
@onready var _food_bar: ProgressBar = %FoodBar
@onready var _food_notch: ColorRect = %FoodNotch
@onready var _food_label: Label = %FoodValue
@onready var _water_bar: ProgressBar = %WaterBar
@onready var _water_notch: ColorRect = %WaterNotch
@onready var _water_label: Label = %WaterValue

@onready var _caps_label: Label = %CapsValue
@onready var _fps_label: Label = %FpsValue

@onready var _toast_panel: PanelContainer = %ToastPanel
@onready var _toast_label: Label = %ToastLabel
@onready var _build_banner: PanelContainer = %BuildModeBanner
@onready var _build_banner_label: Label = %BuildModeLabel

@onready var _dweller_list_panel: PanelContainer = %DwellerListPanel
@onready var _dweller_list_rows: VBoxContainer = %DwellerListRows
@onready var _close_list_btn: Button = %CloseListBtn

@onready var _term_panel: PanelContainer = %TerminalMenuPanel
@onready var _term_stats_label: Label = %TermStatsLabel
@onready var _term_open_dwellers_btn: Button = %TermOpenDwellersBtn
@onready var _term_open_inventory_btn: Button = %TermOpenInventoryBtn
@onready var _term_toggle_fps_btn: Button = %TermToggleFpsBtn
@onready var _close_term_btn: Button = %CloseTermBtn

@onready var _inv_panel: PanelContainer = %InventoryPanel
@onready var _inv_header_lbl: Label = %InventoryHeaderLabel
@onready var _inv_rows: VBoxContainer = %InventoryRows
@onready var _close_inv_btn: Button = %CloseInventoryBtn

@onready var _exp_setup_panel: PanelContainer = %ExpeditionSetupPanel
@onready var _exp_setup_info: Label = %ExpSetupInfo
@onready var _exp_stim_dec_btn: Button = %ExpStimDecBtn
@onready var _exp_stim_val: Label = %ExpStimVal
@onready var _exp_stim_inc_btn: Button = %ExpStimIncBtn
@onready var _exp_rad_dec_btn: Button = %ExpRadDecBtn
@onready var _exp_rad_val: Label = %ExpRadVal
@onready var _exp_rad_inc_btn: Button = %ExpRadIncBtn
@onready var _exp_start_btn: Button = %ExpStartBtn
@onready var _exp_cancel_btn: Button = %ExpCancelBtn

@onready var _exp_log_panel: PanelContainer = %ExpeditionLogPanel
@onready var _exp_log_header: Label = %ExpLogHeader
@onready var _exp_next_btn: Button = %ExpNextBtn
@onready var _close_exp_log_btn: Button = %CloseExpLogBtn
@onready var _exp_log_status: Label = %ExpLogStatus
@onready var _exp_log_rows: VBoxContainer = %ExpLogRows
@onready var _exp_action_btn: Button = %ExpActionBtn

@onready var _build_drawer: PanelContainer = %BuildDrawer
@onready var _build_cards_box: HBoxContainer = %BuildCardsBox
@onready var _build_toggle_btn: Button = %BuildToggleButton
@onready var _terminal_btn: Button = %TerminalButton

@onready var _inspector_panel: PanelContainer = %InspectorPanel
@onready var _insp_title: Label = %InspectorTitle
@onready var _insp_stats: Label = %InspectorStats
@onready var _insp_rush_btn: Button = %RushButton
@onready var _insp_upgrade_btn: Button = %UpgradeButton
@onready var _insp_demolish_btn: Button = %DemolishButton
@onready var _insp_close_btn: Button = %CloseInspectorButton

@onready var _dweller_panel: PanelContainer = %DwellerCardPanel
@onready var _dw_portrait: TextureRect = %DwellerPortrait
@onready var _dw_name_lbl: Label = %DwellerNameLabel
@onready var _dw_task_lbl: Label = %DwellerTaskLabel
@onready var _dw_vitals_lbl: Label = %DwellerVitalsLabel
@onready var _dw_stats_box: HBoxContainer = %DwellerStatsBox
@onready var _dw_close_btn: Button = %CloseDwellerButton
@onready var _dw_equip_row: HBoxContainer = %DwellerEquipRow
@onready var _dw_equip_wpn_btn: Button = %DwEquipWeaponBtn
@onready var _dw_equip_out_btn: Button = %DwEquipOutfitBtn
@onready var _dw_use_stim_btn: Button = %DwUseStimBtn
@onready var _dw_use_rad_btn: Button = %DwUseRadBtn

var ui_state: UIState = UIState.NONE
var _inspected_room: VaultRoom = null
var _inspected_dweller: PixelDweller = null
var _setup_exp_dweller: PixelDweller = null
var _setup_stim_count: int = 1
var _setup_rad_count: int = 0
var _active_exp_idx: int = 0

var _fps_timer: float = 0.0
var _toast_timer: float = 0.0
var _show_fps: bool = true
var _vault_manager: VaultManager = null
var _active_build_room: String = ""
var _current_caps: int = 0
var _last_state: Dictionary = {}

var _style_bar_green: StyleBoxFlat
var _style_bar_red: StyleBoxFlat
var _icon_hammer: Texture2D
var _icon_close: Texture2D

const BASE_MARGIN_H: int = 14
const BASE_MARGIN_V: int = 10
const TOAST_DURATION: float = 2.6
const TOAST_FADE_SEC: float = 0.65

const ROOM_FUNC_TAGS: Dictionary = {
	"power_generator": "+Enerji Üretimi",
	"water_treatment": "+Temiz Su",
	"hydroponics": "+Yemek Üretimi",
	"medbay": "+Stimpack Üretir",
	"science_lab": "+RadAway Üretir",
	"living_quarters": "+Sakin Kapasitesi",
	"storage": "+Eşya Deposu",
	"elevator": "+Kat Erişimi",
}


func _ready() -> void:
	_icon_hammer = load("res://assets/sprites/icon_hammer.png")
	_icon_close = load("res://assets/sprites/icon_close.png")

	_style_bar_green = StyleBoxFlat.new()
	_style_bar_green.bg_color = Color(0.21, 0.82, 0.41, 1.0)
	_style_bar_green.set_corner_radius_all(2)

	_style_bar_red = StyleBoxFlat.new()
	_style_bar_red.bg_color = Color(0.88, 0.25, 0.23, 1.0)
	_style_bar_red.set_corner_radius_all(2)

	_apply_safe_area_margins()
	get_viewport().size_changed.connect(_apply_safe_area_margins)

	_dweller_badge_btn.pressed.connect(_toggle_dweller_list)
	_expedition_badge_btn.pressed.connect(_open_expedition_log)
	_close_list_btn.pressed.connect(func(): _set_ui_state(UIState.NONE))

	_terminal_btn.pressed.connect(_toggle_terminal_menu)
	_close_term_btn.pressed.connect(func(): _set_ui_state(UIState.NONE))
	_term_open_dwellers_btn.pressed.connect(_open_dweller_list)
	_term_open_inventory_btn.pressed.connect(_open_inventory_panel)
	_term_toggle_fps_btn.pressed.connect(_on_toggle_fps_pressed)
	_close_inv_btn.pressed.connect(func(): _set_ui_state(UIState.NONE))

	_exp_stim_dec_btn.pressed.connect(func():
		_setup_stim_count = maxi(0, _setup_stim_count - 1)
		_refresh_expedition_setup_labels()
	)
	_exp_stim_inc_btn.pressed.connect(func():
		var avail_s: int = int(_last_state.get("stimpaks", 0))
		_setup_stim_count = mini(avail_s, _setup_stim_count + 1)
		_refresh_expedition_setup_labels()
	)
	_exp_rad_dec_btn.pressed.connect(func():
		_setup_rad_count = maxi(0, _setup_rad_count - 1)
		_refresh_expedition_setup_labels()
	)
	_exp_rad_inc_btn.pressed.connect(func():
		var avail_r: int = int(_last_state.get("radaways", 0))
		_setup_rad_count = mini(avail_r, _setup_rad_count + 1)
		_refresh_expedition_setup_labels()
	)
	_exp_cancel_btn.pressed.connect(func(): _set_ui_state(UIState.NONE))
	_exp_start_btn.pressed.connect(func():
		if _setup_exp_dweller != null and is_instance_valid(_setup_exp_dweller):
			var d: PixelDweller = _setup_exp_dweller
			var sc: int = _setup_stim_count
			var rc: int = _setup_rad_count
			_set_ui_state(UIState.NONE)
			start_expedition_requested.emit(d, sc, rc)
	)

	_close_exp_log_btn.pressed.connect(func(): _set_ui_state(UIState.NONE))
	_exp_next_btn.pressed.connect(func():
		if _vault_manager != null and not _vault_manager.get_expeditions().is_empty():
			_active_exp_idx = (_active_exp_idx + 1) % _vault_manager.get_expeditions().size()
			_refresh_expedition_log_panel()
	)
	_exp_action_btn.pressed.connect(_on_exp_action_pressed)

	_build_toggle_btn.pressed.connect(_on_build_toggle_pressed)
	_insp_rush_btn.pressed.connect(func(): rush_requested.emit())
	_insp_upgrade_btn.pressed.connect(func(): upgrade_requested.emit())
	_insp_demolish_btn.pressed.connect(func(): demolish_requested.emit())
	_insp_close_btn.pressed.connect(func():
		_set_ui_state(UIState.NONE)
		world_selection_cleared.emit()
	)
	_dw_close_btn.pressed.connect(func():
		_set_ui_state(UIState.NONE)
		world_selection_cleared.emit()
	)
	_dw_equip_wpn_btn.pressed.connect(func():
		if _inspected_dweller != null and is_instance_valid(_inspected_dweller):
			equip_weapon_requested.emit(_inspected_dweller)
	)
	_dw_equip_out_btn.pressed.connect(func():
		if _inspected_dweller != null and is_instance_valid(_inspected_dweller):
			equip_outfit_requested.emit(_inspected_dweller)
	)
	_dw_use_stim_btn.pressed.connect(func():
		if _inspected_dweller != null and is_instance_valid(_inspected_dweller):
			use_stimpak_requested.emit(_inspected_dweller)
	)
	_dw_use_rad_btn.pressed.connect(func():
		if _inspected_dweller != null and is_instance_valid(_inspected_dweller):
			use_radaway_requested.emit(_inspected_dweller)
	)

	_toast_panel.visible = false
	_set_ui_state(UIState.NONE)
	_refresh_fps()


func bind_vault_manager(manager: VaultManager) -> void:
	_vault_manager = manager
	_rebuild_drawer_cards()


func _set_ui_state(new_state: UIState) -> void:
	ui_state = new_state

	_inspector_panel.visible = (ui_state == UIState.ROOM_PANEL)
	_dweller_panel.visible = (ui_state == UIState.DWELLER_PANEL)
	_build_drawer.visible = (ui_state == UIState.BUILD_MENU)
	_build_banner.visible = (ui_state == UIState.BUILD_PLACEMENT)
	_term_panel.visible = (ui_state == UIState.TERMINAL)
	_dweller_list_panel.visible = (ui_state == UIState.DWELLER_LIST)
	_inv_panel.visible = (ui_state == UIState.INVENTORY)
	_exp_setup_panel.visible = (ui_state == UIState.EXPEDITION_SETUP)
	_exp_log_panel.visible = (ui_state == UIState.EXPEDITION_LOG)

	if ui_state != UIState.ROOM_PANEL:
		_inspected_room = null
	if ui_state != UIState.DWELLER_PANEL:
		_inspected_dweller = null
	if ui_state != UIState.EXPEDITION_SETUP:
		_setup_exp_dweller = null
	if ui_state != UIState.BUILD_PLACEMENT:
		_active_build_room = ""

	# Strictly sync Hammer <-> X icon on EVERY state transition
	var in_build_ui: bool = (ui_state == UIState.BUILD_MENU or ui_state == UIState.BUILD_PLACEMENT)
	_build_toggle_btn.icon = _icon_close if in_build_ui else _icon_hammer


func _process(delta: float) -> void:
	_fps_timer += delta
	if _fps_timer >= 0.25:
		_fps_timer = 0.0
		_refresh_fps()

	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast_panel.visible = false
			_toast_panel.modulate.a = 1.0
		elif _toast_timer < TOAST_FADE_SEC:
			_toast_panel.modulate.a = clampf(_toast_timer / TOAST_FADE_SEC, 0.0, 1.0)


func update_state(state: Dictionary) -> void:
	_last_state = state
	var e: int = int(state.get("energy", 0))
	var e_max: int = max(1, int(state.get("energy_max", 100)))
	var e_th: float = float(state.get("energy_threshold", 0.25))

	var w: int = int(state.get("water", 0))
	var w_max: int = max(1, int(state.get("water_max", 100)))
	var w_th: float = float(state.get("water_threshold", 0.25))

	var f: int = int(state.get("food", 0))
	var f_max: int = max(1, int(state.get("food_max", 100)))
	var f_th: float = float(state.get("food_threshold", 0.25))

	_current_caps = int(state.get("caps", 0))
	var dw: int = int(state.get("dwellers", 0))
	var dw_max: int = max(1, int(state.get("dwellers_max", 6)))
	var hap: int = int(state.get("happiness", 80))

	_update_resource_bar(_energy_bar, _energy_notch, _energy_label, e, e_max, e_th)
	_update_resource_bar(_food_bar, _food_notch, _food_label, f, f_max, f_th)
	_update_resource_bar(_water_bar, _water_notch, _water_label, w, w_max, w_th)

	_caps_label.text = str(_current_caps)
	_dwellers_label.text = "%d/%d" % [dw, dw_max]
	_happiness_label.text = "%%%d" % hap
	if hap >= 70:
		_happiness_label.add_theme_color_override("font_color", Color(0.45, 0.96, 0.58, 1.0))
	elif hap >= 40:
		_happiness_label.add_theme_color_override("font_color", Color(0.95, 0.78, 0.40, 1.0))
	else:
		_happiness_label.add_theme_color_override("font_color", Color(0.95, 0.36, 0.34, 1.0))

	# Floating Expedition badge
	var exp_count: int = int(state.get("expedition_count", 0))
	var exp_ready: int = int(state.get("expedition_ready_count", 0))
	_expedition_badge_btn.visible = exp_count > 0
	if exp_ready > 0:
		_expedition_badge_btn.text = "KEŞİF DÖNDÜ! (%d)" % exp_ready
		_expedition_badge_btn.add_theme_color_override("font_color", Color(0.98, 0.84, 0.36, 1.0))
	else:
		_expedition_badge_btn.text = "KEŞİFTE (%d)" % exp_count
		_expedition_badge_btn.add_theme_color_override("font_color", Color(0.55, 0.98, 0.65, 1.0))

	# ONLY refresh labels inside the currently active UIState — NEVER destroy buttons mid-tap!
	match ui_state:
		UIState.ROOM_PANEL:
			if _inspected_room != null and is_instance_valid(_inspected_room):
				_refresh_room_panel_labels(_inspected_room)
			else:
				_set_ui_state(UIState.NONE)
		UIState.DWELLER_PANEL:
			if _inspected_dweller != null and is_instance_valid(_inspected_dweller):
				_refresh_dweller_card_labels(_inspected_dweller)
			else:
				_set_ui_state(UIState.NONE)
		UIState.TERMINAL:
			_refresh_terminal_stats()
		UIState.EXPEDITION_LOG:
			_refresh_expedition_log_panel()


func _update_resource_bar(bar: ProgressBar, notch: ColorRect, lbl: Label, val: int, max_val: int, thresh: float) -> void:
	bar.max_value = max_val
	bar.value = clamp(val, 0, max_val)
	lbl.text = "%d/%d" % [val, max_val]

	var t: float = clampf(thresh, 0.12, 0.85)
	notch.anchor_left = t
	notch.anchor_right = t

	var ratio: float = float(val) / float(max(1, max_val))
	bar.add_theme_stylebox_override("fill", _style_bar_red if ratio < t else _style_bar_green)


func play_collect_flight(screen_origin: Vector2, resource_key: String) -> void:
	var target_ctrl: Control = null
	var icon_path: String = "res://assets/sprites/icon_caps.png"
	match resource_key:
		"energy":
			target_ctrl = _energy_bar.get_parent().get_parent().get_parent() as Control
			icon_path = "res://assets/sprites/icon_energy.png"
		"food":
			target_ctrl = _food_bar.get_parent().get_parent().get_parent() as Control
			icon_path = "res://assets/sprites/icon_food.png"
		"water":
			target_ctrl = _water_bar.get_parent().get_parent().get_parent() as Control
			icon_path = "res://assets/sprites/icon_water.png"
		"stimpak":
			target_ctrl = _terminal_btn
			icon_path = "res://assets/sprites/item_stimpak.png"
		"radaway":
			target_ctrl = _terminal_btn
			icon_path = "res://assets/sprites/item_radaway.png"
		"caps":
			target_ctrl = _caps_label.get_parent().get_parent() as Control
			icon_path = "res://assets/sprites/icon_caps.png"

	if target_ctrl == null:
		return

	var tex: Texture2D = load(icon_path)
	if tex == null:
		return

	var target_pos: Vector2 = target_ctrl.get_global_rect().get_center()
	var count: int = 5
	for i in range(count):
		var fly := TextureRect.new()
		fly.texture = tex
		fly.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		fly.custom_minimum_size = Vector2(26, 26)
		fly.size = Vector2(26, 26)
		fly.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		fly.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		fly.mouse_filter = Control.MOUSE_FILTER_IGNORE
		fly.z_index = 50
		var burst_offset := Vector2(randf_range(-42.0, 42.0), randf_range(-28.0, 22.0))
		var p0: Vector2 = screen_origin + burst_offset - Vector2(13.0, 13.0)
		var p2: Vector2 = target_pos - Vector2(13.0, 13.0)
		var arc_side: float = randf_range(-110.0, 110.0)
		var p1: Vector2 = (p0 + p2) * 0.5 + Vector2(arc_side, -65.0)
		fly.position = p0
		add_child(fly)

		var dur: float = 0.52 + float(i) * 0.06
		var is_last: bool = (i == count - 1)
		var tw: Tween = create_tween()
		tw.tween_method(func(t: float):
			if not is_instance_valid(fly):
				return
			var inv: float = 1.0 - t
			fly.position = inv * inv * p0 + 2.0 * inv * t * p1 + t * t * p2
			var s: float = lerpf(1.15, 0.72, t)
			fly.scale = Vector2(s, s)
		, 0.0, 1.0, dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		tw.tween_callback(func():
			if is_instance_valid(fly):
				fly.queue_free()
			if is_last:
				_pulse_control(target_ctrl)
		)


func _pulse_control(ctrl: Control) -> void:
	if ctrl == null or not is_instance_valid(ctrl):
		return
	ctrl.pivot_offset = ctrl.size * 0.5
	var tw: Tween = create_tween()
	tw.set_parallel(true)
	tw.tween_property(ctrl, "scale", Vector2(1.13, 1.13), 0.10).set_ease(Tween.EASE_OUT)
	tw.tween_property(ctrl, "modulate", Color(1.45, 1.55, 1.45, 1.0), 0.10)
	tw.chain().set_parallel(true)
	tw.tween_property(ctrl, "scale", Vector2(1.0, 1.0), 0.18).set_ease(Tween.EASE_IN)
	tw.tween_property(ctrl, "modulate", Color(1.0, 1.0, 1.0, 1.0), 0.18)


func show_room_inspector(room: VaultRoom) -> void:
	if room == null:
		if ui_state == UIState.ROOM_PANEL:
			_set_ui_state(UIState.NONE)
		return
	_inspected_room = room
	_set_ui_state(UIState.ROOM_PANEL)
	_refresh_room_panel_labels(room)


func _refresh_room_panel_labels(room: VaultRoom) -> void:
	var rname: String = str(room.room_def.get("name", room.room_id)).to_upper()
	_insp_title.text = "%s — Lv.%d" % [rname, room.level]

	var occ_count: int = _vault_manager.get_room_occupants(room).size() if _vault_manager != null else 0
	var max_occ: int = room.get_max_dwellers()
	var active_workers: int = _vault_manager.get_room_active_workers(room).size() if _vault_manager != null else 0

	if room.is_production_room():
		var amt: int = room.get_production_amount()
		var prod: Dictionary = room.room_def.get("production", {})
		var rk: String = str(prod.get("resource", ""))
		var rlbl: String = {
			"energy": "Enerji",
			"water": "Su",
			"food": "Yemek",
			"stimpak": "Stimpack",
			"radaway": "RadAway",
		}.get(rk, rk)
		var timer_txt: String = ""
		if room.fire_active:
			timer_txt = "YANGIN!"
		elif not room.is_powered:
			timer_txt = "ENERJİ YOK"
		elif room.ready_to_collect:
			timer_txt = "TOPLAMAYA HAZIR!"
		elif active_workers <= 0:
			timer_txt = "Çalışan Yok"
		else:
			timer_txt = "%ds kaldı" % room.get_remaining_seconds()
		_insp_stats.text = "+%d %s  •  %s  •  Sakin: %d/%d" % [amt, rlbl, timer_txt, occ_count, max_occ]
	else:
		var occ_str: String = "  •  Sakin: %d/%d" % [occ_count, max_occ] if max_occ > 0 else ""
		_insp_stats.text = "%s%s" % [room.get_stat_summary(), occ_str]

	if room.is_production_room():
		_insp_rush_btn.visible = true
		var risk: int = _vault_manager.get_room_rush_risk(room) if _vault_manager != null else 25
		_insp_rush_btn.text = "RUSH %%%d" % risk
		_insp_rush_btn.disabled = room.fire_active or (not room.is_powered) or active_workers <= 0
	else:
		_insp_rush_btn.visible = false

	var upg_cost: int = room.get_upgrade_cost()
	if upg_cost < 0:
		_insp_upgrade_btn.text = "MAKS."
		_insp_upgrade_btn.disabled = true
	else:
		_insp_upgrade_btn.text = "%d" % upg_cost
		_insp_upgrade_btn.disabled = _current_caps < upg_cost

	var can_demolish: bool = bool(room.room_def.get("destructible", true))
	if _vault_manager != null:
		var check: Dictionary = _vault_manager.can_demolish_room(room)
		can_demolish = bool(check.get("ok", false))
	_insp_demolish_btn.disabled = not can_demolish
	_insp_demolish_btn.modulate = Color(1, 1, 1, 1) if can_demolish else Color(0.45, 0.45, 0.45, 0.55)
	_insp_demolish_btn.tooltip_text = "Yık (+%d Hurda)" % room.get_refund_caps() if can_demolish else "Yıkılamaz"


func show_dweller_card(dweller: PixelDweller) -> void:
	if dweller == null:
		if ui_state == UIState.DWELLER_PANEL:
			_set_ui_state(UIState.NONE)
		return
	_inspected_dweller = dweller
	_set_ui_state(UIState.DWELLER_PANEL)

	var sheet: Texture2D = load("res://assets/sprites/dweller_sheet_%d.png" % dweller.variant_index)
	if sheet != null:
		var atlas := AtlasTexture.new()
		atlas.atlas = sheet
		atlas.region = Rect2(0.0, 0.0, 16.0, 28.0)
		_dw_portrait.texture = atlas

	_refresh_dweller_card_labels(dweller)
	_rebuild_dweller_stat_bars(dweller)


func _refresh_dweller_card_labels(dweller: PixelDweller) -> void:
	_dw_name_lbl.text = dweller.dweller_name.to_upper()
	_dw_task_lbl.text = dweller.get_task_label()
	_dw_vitals_lbl.text = "CAN: %d/%d  •  MUT: %%%d  •  RAD: %%%d" % [
		int(round(dweller.hp)),
		int(round(dweller.max_hp)),
		int(round(dweller.happiness)),
		int(round(dweller.radiation)),
	]

	_dw_equip_row.visible = not dweller.is_visitor
	if not dweller.is_visitor and _vault_manager != null:
		var wname: String = "Yumruk (1-2)"
		if not dweller.equipped_weapon_id.is_empty():
			var wd: Dictionary = _vault_manager.get_item_def(dweller.equipped_weapon_id)
			wname = "%s (%d-%d)" % [str(wd.get("name", "?")), int(wd.get("damage_min", 2)), int(wd.get("damage_max", 4))]
		_dw_equip_wpn_btn.text = "SİLAH: %s" % wname

		var oname: String = "Standart Tulum"
		if not dweller.equipped_outfit_id.is_empty():
			var od: Dictionary = _vault_manager.get_item_def(dweller.equipped_outfit_id)
			oname = str(od.get("name", "?"))
		_dw_equip_out_btn.text = "KIYAFET: %s" % oname

		var s_cnt: int = int(_last_state.get("stimpaks", _vault_manager.stimpaks))
		var r_cnt: int = int(_last_state.get("radaways", _vault_manager.radaways))
		_dw_use_stim_btn.text = "STIM (%d)" % s_cnt
		_dw_use_stim_btn.disabled = s_cnt <= 0 or dweller.hp >= dweller.max_hp - 0.5
		_dw_use_rad_btn.text = "RAD (%d)" % r_cnt
		_dw_use_rad_btn.disabled = r_cnt <= 0 or dweller.radiation <= 0.5


func _rebuild_dweller_stat_bars(dweller: PixelDweller) -> void:
	for child in _dw_stats_box.get_children():
		child.queue_free()

	var stat_items: Array = [
		["GÜÇ", "S", Color(0.95, 0.72, 0.36, 1.0)],
		["ALGI", "P", Color(0.42, 0.80, 0.90, 1.0)],
		["ÇEV", "A", Color(0.45, 0.92, 0.54, 1.0)],
		["DAY", "E", Color(0.88, 0.52, 0.42, 1.0)],
		["ŞANS", "L", Color(0.92, 0.82, 0.46, 1.0)],
	]
	for item in stat_items:
		var lbl_name: String = item[0]
		var key: String = item[1]
		var col: Color = item[2]
		var base_val: int = dweller.get_base_stat(key)
		var bonus: int = dweller.get_stat_bonus(key)
		var total_val: int = dweller.get_stat(key)

		var col_box := VBoxContainer.new()
		col_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col_box.add_theme_constant_override("separation", 3)

		var top_lbl := Label.new()
		if bonus > 0:
			top_lbl.text = "%s\n%d (+%d)" % [lbl_name, base_val, bonus]
			top_lbl.add_theme_color_override("font_color", Color(0.42, 1.0, 0.55, 1.0))
		else:
			top_lbl.text = "%s\n%d" % [lbl_name, total_val]
			top_lbl.add_theme_color_override("font_color", col)
		top_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		top_lbl.add_theme_font_size_override("font_size", 12)
		col_box.add_child(top_lbl)

		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(52, 10)
		bar.max_value = 10
		bar.value = clamp(total_val, 0, 10)
		bar.show_percentage = false
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0.035, 0.055, 0.05, 0.96)
		bg.set_border_width_all(1)
		bg.border_color = Color(0.2, 0.45, 0.28, 0.8)
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color(0.35, 0.96, 0.48, 1.0) if bonus > 0 else col
		bar.add_theme_stylebox_override("background", bg)
		bar.add_theme_stylebox_override("fill", fill)
		col_box.add_child(bar)

		_dw_stats_box.add_child(col_box)


# --- Phase 3: Inventory & Expedition Modals ---

func _open_inventory_panel() -> void:
	if _vault_manager == null:
		return
	if ui_state == UIState.BUILD_PLACEMENT:
		build_cancelled.emit()
	world_selection_cleared.emit()
	_set_ui_state(UIState.INVENTORY)

	for c in _inv_rows.get_children():
		c.queue_free()

	var inv: Dictionary = _vault_manager.get_inventory_summary()
	_inv_header_lbl.text = "SIĞINAK DEPOSU (%d/%d Eşya)" % [int(inv["total_items"]), int(inv["max_items"])]

	_add_inv_row("res://assets/sprites/item_stimpak.png", "Stimpack", "Can +%50 yeniler", "x%d / %d" % [int(inv["stimpaks"]), int(inv["stimpak_max"])], Color(0.96, 0.54, 0.48, 1.0))
	_add_inv_row("res://assets/sprites/item_radaway.png", "RadAway", "Radyasyon temizler", "x%d / %d" % [int(inv["radaways"]), int(inv["radaway_max"])], Color(0.96, 0.84, 0.42, 1.0))

	var weapons: Dictionary = inv["weapons"]
	for wid in weapons.keys():
		var wd: Dictionary = _vault_manager.get_item_def(str(wid))
		var sub: String = "Silah • %d-%d Hasar" % [int(wd.get("damage_min", 2)), int(wd.get("damage_max", 4))]
		_add_inv_row(str(wd.get("icon", "")), str(wd.get("name", wid)), sub, "x%d" % int(weapons[wid]), Color(0.96, 0.82, 0.48, 1.0))

	var outfits: Dictionary = inv["outfits"]
	for oid in outfits.keys():
		var od: Dictionary = _vault_manager.get_item_def(str(oid))
		var sub: String = str(od.get("description", "Kıyafet"))
		_add_inv_row(str(od.get("icon", "")), str(od.get("name", oid)), sub, "x%d" % int(outfits[oid]), Color(0.48, 0.96, 0.60, 1.0))

	if weapons.is_empty() and outfits.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "Depoda boşta silah veya kıyafet yok. Çorak yüzey keşfinden yeni ganimet bulabilirsin."
		empty_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		empty_lbl.add_theme_font_size_override("font_size", 12)
		empty_lbl.add_theme_color_override("font_color", Color(0.68, 0.78, 0.70, 0.9))
		_inv_rows.add_child(empty_lbl)


func _add_inv_row(icon_path: String, title: String, subtitle: String, qty_txt: String, col: Color) -> void:
	var panel := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.06, 0.10, 0.088, 0.92)
	st.set_border_width_all(1)
	st.border_color = Color(0.24, 0.62, 0.36, 0.75)
	st.set_corner_radius_all(5)
	st.content_margin_left = 8
	st.content_margin_right = 10
	st.content_margin_top = 6
	st.content_margin_bottom = 6
	panel.add_theme_stylebox_override("panel", st)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 10)
	panel.add_child(hbox)

	if not icon_path.is_empty() and ResourceLoader.exists(icon_path):
		var ic := TextureRect.new()
		ic.texture = load(icon_path)
		ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		ic.custom_minimum_size = Vector2(28, 28)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		hbox.add_child(ic)

	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var t_lbl := Label.new()
	t_lbl.text = title
	t_lbl.add_theme_font_size_override("font_size", 13)
	t_lbl.add_theme_color_override("font_color", col)
	v.add_child(t_lbl)
	var s_lbl := Label.new()
	s_lbl.text = subtitle
	s_lbl.add_theme_font_size_override("font_size", 11)
	s_lbl.add_theme_color_override("font_color", Color(0.76, 0.86, 0.78, 0.9))
	v.add_child(s_lbl)
	hbox.add_child(v)

	var q_lbl := Label.new()
	q_lbl.text = qty_txt
	q_lbl.add_theme_font_size_override("font_size", 14)
	q_lbl.add_theme_color_override("font_color", Color(0.92, 0.98, 0.93, 1.0))
	hbox.add_child(q_lbl)

	_inv_rows.add_child(panel)


func open_expedition_setup(dweller: PixelDweller) -> void:
	if dweller == null or not is_instance_valid(dweller) or _vault_manager == null:
		return
	_setup_exp_dweller = dweller
	_setup_stim_count = mini(1, _vault_manager.stimpaks)
	_setup_rad_count = mini(1, _vault_manager.radaways)
	_set_ui_state(UIState.EXPEDITION_SETUP)
	_refresh_expedition_setup_labels()


func _refresh_expedition_setup_labels() -> void:
	if _setup_exp_dweller == null or not is_instance_valid(_setup_exp_dweller) or _vault_manager == null:
		return
	var d: PixelDweller = _setup_exp_dweller
	var wname: String = "Yumruk (1-2)"
	if not d.equipped_weapon_id.is_empty():
		var wd: Dictionary = _vault_manager.get_item_def(d.equipped_weapon_id)
		wname = "%s (%d-%d)" % [str(wd.get("name", "?")), int(wd.get("damage_min", 2)), int(wd.get("damage_max", 4))]
	var oname: String = "Standart Tulum"
	if not d.equipped_outfit_id.is_empty():
		var od: Dictionary = _vault_manager.get_item_def(d.equipped_outfit_id)
		oname = str(od.get("name", "?"))
	_exp_setup_info.text = "Sakin: %s (CAN %d/%d)\nSilah: %s  •  Kıyafet: %s" % [
		d.dweller_name.to_upper(), int(round(d.hp)), int(round(d.max_hp)), wname, oname
	]
	_exp_stim_val.text = "%d / %d" % [_setup_stim_count, _vault_manager.stimpaks]
	_exp_rad_val.text = "%d / %d" % [_setup_rad_count, _vault_manager.radaways]


func _open_expedition_log() -> void:
	if _vault_manager == null or _vault_manager.get_expeditions().is_empty():
		return
	if ui_state == UIState.BUILD_PLACEMENT:
		build_cancelled.emit()
	world_selection_cleared.emit()
	_active_exp_idx = clampi(_active_exp_idx, 0, _vault_manager.get_expeditions().size() - 1)
	_set_ui_state(UIState.EXPEDITION_LOG)
	_refresh_expedition_log_panel()


func _refresh_expedition_log_panel() -> void:
	if _vault_manager == null:
		return
	var exps: Array[Dictionary] = _vault_manager.get_expeditions()
	if exps.is_empty():
		_set_ui_state(UIState.NONE)
		return
	_active_exp_idx = clampi(_active_exp_idx, 0, exps.size() - 1)
	var ex: Dictionary = exps[_active_exp_idx]
	var d: PixelDweller = ex["dweller"]
	var ready: bool = bool(ex.get("ready_to_collect", false))
	var returning: bool = bool(ex.get("returning", false))

	_exp_next_btn.visible = exps.size() > 1
	var status_tag: String = "KAPIDA BEKLİYOR!" if ready else ("DÖNÜYOR (%ds)" % int(round(float(ex.get("return_timer", 0.0)))) if returning else "KEŞİFTE")
	_exp_log_header.text = "KEŞİF GÜNLÜĞÜ — %s [%s]" % [d.dweller_name.to_upper(), status_tag]

	var items_arr: Array = ex.get("items_found", [])
	_exp_log_status.text = "CAN: %d/%d • RAD: %%%d • STIM: %d • RAD: %d • HURDA: +%d • EŞYA: %d" % [
		int(round(d.hp)), int(round(d.max_hp)), int(round(d.radiation)),
		int(ex.get("stimpaks", 0)), int(ex.get("radaways", 0)),
		int(ex.get("caps_found", 0)), items_arr.size()
	]

	for c in _exp_log_rows.get_children():
		c.queue_free()
	var logs: Array = ex.get("logs", [])
	for line in logs:
		var l := Label.new()
		l.text = str(line)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.add_theme_font_size_override("font_size", 12)
		l.add_theme_color_override("font_color", Color(0.84, 0.96, 0.86, 1.0))
		_exp_log_rows.add_child(l)

	if ready:
		_exp_action_btn.text = "GANİMETİ TOPLA & İÇERİ AL"
		_exp_action_btn.disabled = false
	elif returning:
		_exp_action_btn.text = "SIĞINAĞA DÖNÜYOR (%ds)..." % int(round(float(ex.get("return_timer", 0.0))))
		_exp_action_btn.disabled = true
	else:
		_exp_action_btn.text = "GERİ ÇAĞIR"
		_exp_action_btn.disabled = false


func _on_exp_action_pressed() -> void:
	if _vault_manager == null:
		return
	var exps: Array[Dictionary] = _vault_manager.get_expeditions()
	if _active_exp_idx < 0 or _active_exp_idx >= exps.size():
		return
	var ex: Dictionary = exps[_active_exp_idx]
	if bool(ex.get("ready_to_collect", false)):
		collect_expedition_requested.emit(_active_exp_idx)
		if _vault_manager.get_expeditions().is_empty():
			_set_ui_state(UIState.NONE)
		else:
			_refresh_expedition_log_panel()
	elif not bool(ex.get("returning", false)):
		recall_expedition_requested.emit(_active_exp_idx)
		_refresh_expedition_log_panel()


func close_overlays() -> void:
	_set_ui_state(UIState.NONE)


func set_active_build_mode(room_id: String) -> void:
	if room_id.is_empty():
		if ui_state == UIState.BUILD_PLACEMENT:
			_set_ui_state(UIState.NONE)
		else:
			_active_build_room = ""
	else:
		_active_build_room = room_id
		var rname: String = room_id
		if _vault_manager != null and _vault_manager.rooms_defs.has(room_id):
			rname = str(_vault_manager.rooms_defs[room_id].get("name", room_id))
		_build_banner_label.text = "İNŞA MODU: %s — Uygun boş kayaya dokun" % rname
		_set_ui_state(UIState.BUILD_PLACEMENT)


func show_toast(text: String) -> void:
	_toast_label.text = text
	_toast_panel.modulate.a = 1.0
	_toast_panel.visible = true
	_toast_timer = TOAST_DURATION


func _toggle_dweller_list() -> void:
	if ui_state == UIState.DWELLER_LIST:
		_set_ui_state(UIState.NONE)
	else:
		_open_dweller_list()


func _open_dweller_list() -> void:
	if _vault_manager == null:
		return
	if ui_state == UIState.BUILD_PLACEMENT:
		build_cancelled.emit()
	world_selection_cleared.emit()
	_set_ui_state(UIState.DWELLER_LIST)

	for child in _dweller_list_rows.get_children():
		child.queue_free()

	for d in _vault_manager.get_all_dwellers():
		if not is_instance_valid(d):
			continue
		var row_btn := Button.new()
		row_btn.custom_minimum_size = Vector2(0, 50)
		row_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var st := StyleBoxFlat.new()
		st.bg_color = Color(0.06, 0.10, 0.088, 0.92)
		st.set_border_width_all(1)
		st.border_color = Color(0.26, 0.72, 0.40, 0.75)
		st.set_corner_radius_all(5)
		var st_h := st.duplicate()
		st_h.bg_color = Color(0.10, 0.18, 0.14, 0.96)
		st_h.border_color = Color(0.45, 0.96, 0.58, 1.0)
		row_btn.add_theme_stylebox_override("normal", st)
		row_btn.add_theme_stylebox_override("hover", st_h)
		row_btn.add_theme_stylebox_override("pressed", st_h)

		var hbox := HBoxContainer.new()
		hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
		hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_theme_constant_override("separation", 10)
		var pad := MarginContainer.new()
		pad.set_anchors_preset(Control.PRESET_FULL_RECT)
		pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pad.add_theme_constant_override("margin_left", 10)
		pad.add_theme_constant_override("margin_right", 10)
		pad.add_child(hbox)
		row_btn.add_child(pad)

		var sheet: Texture2D = load("res://assets/sprites/dweller_sheet_%d.png" % d.variant_index)
		if sheet != null:
			var atlas := AtlasTexture.new()
			atlas.atlas = sheet
			atlas.region = Rect2(0.0, 0.0, 16.0, 28.0)
			var p_rect := TextureRect.new()
			p_rect.texture = atlas
			p_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			p_rect.custom_minimum_size = Vector2(22, 38)
			p_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			p_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			p_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hbox.add_child(p_rect)

		var name_lbl := Label.new()
		name_lbl.text = "%s  •  %s" % [d.dweller_name.to_upper(), d.get_task_label()]
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.add_theme_font_size_override("font_size", 13)
		name_lbl.add_theme_color_override("font_color", Color(0.88, 0.96, 0.90, 1.0))
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_child(name_lbl)

		var hap_lbl := Label.new()
		hap_lbl.text = "%%%d" % int(round(d.happiness))
		hap_lbl.add_theme_font_size_override("font_size", 13)
		hap_lbl.add_theme_color_override("font_color", Color(0.45, 0.96, 0.58, 1.0))
		hap_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_child(hap_lbl)

		var target_d: PixelDweller = d
		row_btn.pressed.connect(func():
			_set_ui_state(UIState.NONE)
			dweller_focus_requested.emit(target_d)
		)
		_dweller_list_rows.add_child(row_btn)


func _toggle_terminal_menu() -> void:
	if ui_state == UIState.TERMINAL:
		_set_ui_state(UIState.NONE)
		return
	if ui_state == UIState.BUILD_PLACEMENT:
		build_cancelled.emit()
	world_selection_cleared.emit()
	_refresh_terminal_stats()
	_set_ui_state(UIState.TERMINAL)


func _refresh_terminal_stats() -> void:
	var dw: int = int(_last_state.get("dwellers", 0))
	var dw_max: int = int(_last_state.get("dwellers_max", 6))
	var hap: int = int(_last_state.get("happiness", 80))
	var icnt: int = int(_last_state.get("item_count", 0))
	var stor: int = int(_last_state.get("item_storage", 12))
	var stim: int = int(_last_state.get("stimpaks", 0))
	var rad: int = int(_last_state.get("radaways", 0))
	_term_stats_label.text = "Sakin: %d/%d • Mut: %%%d • Eşya: %d/%d • Stim: %d • Rad: %d" % [dw, dw_max, hap, icnt, stor, stim, rad]
	_term_toggle_fps_btn.text = "FPS GÖSTERGESİ: %s" % ("AÇIK" if _show_fps else "KAPALI")


func _on_toggle_fps_pressed() -> void:
	_show_fps = not _show_fps
	_fps_label.visible = _show_fps
	_refresh_terminal_stats()


func _on_build_toggle_pressed() -> void:
	if ui_state == UIState.BUILD_PLACEMENT:
		build_cancelled.emit()
		_set_ui_state(UIState.NONE)
		return
	if ui_state == UIState.BUILD_MENU:
		_set_ui_state(UIState.NONE)
		return

	world_selection_cleared.emit()
	_rebuild_drawer_cards()
	_set_ui_state(UIState.BUILD_MENU)


func _rebuild_drawer_cards() -> void:
	if _vault_manager == null or _build_cards_box == null:
		return

	for child in _build_cards_box.get_children():
		child.queue_free()

	var caps_tex: Texture2D = load("res://assets/sprites/icon_caps.png")

	for def in _vault_manager.get_buildable_room_defs():
		var rid: String = str(def.get("id", ""))
		var rname: String = str(def.get("name", rid))
		var func_tag: String = str(ROOM_FUNC_TAGS.get(rid, str(def.get("short_desc", ""))))
		var art: Dictionary = def.get("art", {})
		var sprite_path: String = str(art.get("sprite", ""))
		var frames: int = max(1, int(art.get("frames", 1)))
		var cost_info: Dictionary = _vault_manager.get_room_build_cost(rid, 0)
		var base_cost: int = int(cost_info["room_cost"])

		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(158, 108)
		btn.text = ""

		var style_normal := StyleBoxFlat.new()
		style_normal.bg_color = Color(0.06, 0.10, 0.088, 0.96)
		style_normal.set_border_width_all(2)
		style_normal.border_color = Color(0.26, 0.74, 0.40, 0.9)
		style_normal.set_corner_radius_all(6)

		var style_hover := style_normal.duplicate()
		style_hover.bg_color = Color(0.10, 0.18, 0.14, 0.98)
		style_hover.border_color = Color(0.48, 0.98, 0.60, 1.0)

		btn.add_theme_stylebox_override("normal", style_normal)
		btn.add_theme_stylebox_override("hover", style_hover)
		btn.add_theme_stylebox_override("pressed", style_hover)

		var vbox := VBoxContainer.new()
		vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		vbox.add_theme_constant_override("separation", 3)
		btn.add_child(vbox)

		if not sprite_path.is_empty() and ResourceLoader.exists(sprite_path):
			var base_tex: Texture2D = load(sprite_path)
			var preview_tex: Texture2D = base_tex
			if frames > 1 and base_tex != null:
				var atlas := AtlasTexture.new()
				atlas.atlas = base_tex
				var fw: float = float(base_tex.get_width()) / float(frames)
				atlas.region = Rect2(0.0, 0.0, fw, float(base_tex.get_height()))
				preview_tex = atlas

			var thumb := TextureRect.new()
			thumb.texture = preview_tex
			thumb.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			thumb.custom_minimum_size = Vector2(66, 42)
			thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vbox.add_child(thumb)

		var name_lbl := Label.new()
		name_lbl.text = rname
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.add_theme_font_size_override("font_size", 12)
		name_lbl.add_theme_color_override("font_color", Color(0.92, 0.98, 0.93, 1.0))
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(name_lbl)

		var tag_lbl := Label.new()
		tag_lbl.text = func_tag
		tag_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tag_lbl.add_theme_font_size_override("font_size", 10)
		tag_lbl.add_theme_color_override("font_color", Color(0.55, 0.88, 0.62, 1.0))
		tag_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(tag_lbl)

		var price_strip := PanelContainer.new()
		price_strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ps := StyleBoxFlat.new()
		ps.bg_color = Color(0.04, 0.06, 0.055, 0.95)
		ps.content_margin_top = 2
		ps.content_margin_bottom = 2
		price_strip.add_theme_stylebox_override("panel", ps)
		vbox.add_child(price_strip)

		var cost_row := HBoxContainer.new()
		cost_row.alignment = BoxContainer.ALIGNMENT_CENTER
		cost_row.add_theme_constant_override("separation", 4)
		cost_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		price_strip.add_child(cost_row)

		if caps_tex != null:
			var cap_ic := TextureRect.new()
			cap_ic.texture = caps_tex
			cap_ic.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			cap_ic.custom_minimum_size = Vector2(14, 14)
			cap_ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			cap_ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			cap_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cost_row.add_child(cap_ic)

		var cost_lbl := Label.new()
		cost_lbl.text = "%d+ Hurda" % base_cost
		cost_lbl.add_theme_font_size_override("font_size", 11)
		cost_lbl.add_theme_color_override("font_color", Color(0.96, 0.78, 0.42, 1.0))
		cost_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cost_row.add_child(cost_lbl)

		btn.pressed.connect(func():
			build_room_chosen.emit(rid)
		)
		_build_cards_box.add_child(btn)


func _refresh_fps() -> void:
	var fps: int = int(Engine.get_frames_per_second())
	_fps_label.text = "%d FPS" % fps
	if fps >= 55:
		_fps_label.add_theme_color_override("font_color", Color(0.45, 0.86, 0.55, 0.78))
	elif fps >= 35:
		_fps_label.add_theme_color_override("font_color", Color(0.92, 0.72, 0.34, 0.85))
	else:
		_fps_label.add_theme_color_override("font_color", Color(0.92, 0.36, 0.32, 0.9))


func _apply_safe_area_margins() -> void:
	if _safe_margin == null:
		return

	var window_size: Vector2i = DisplayServer.window_get_size()
	var safe_rect: Rect2i = DisplayServer.get_display_safe_area()
	var vp_size: Vector2 = get_viewport().get_visible_rect().size

	var margin_left: int = BASE_MARGIN_H
	var margin_right: int = BASE_MARGIN_H
	var margin_top: int = BASE_MARGIN_V
	var margin_bottom: int = BASE_MARGIN_V

	if window_size.x > 0 and window_size.y > 0 and safe_rect.size.x > 0 and safe_rect.size.y > 0:
		var scale_x: float = vp_size.x / float(window_size.x)
		var scale_y: float = vp_size.y / float(window_size.y)

		var inset_left: int = int(round(maxf(0.0, float(safe_rect.position.x)) * scale_x))
		var inset_top: int = int(round(maxf(0.0, float(safe_rect.position.y)) * scale_y))
		var inset_right: int = int(round(maxf(0.0, float(window_size.x - safe_rect.end.x)) * scale_x))
		var inset_bottom: int = int(round(maxf(0.0, float(window_size.y - safe_rect.end.y)) * scale_y))

		margin_left = BASE_MARGIN_H + inset_left
		margin_right = BASE_MARGIN_H + inset_right
		margin_top = BASE_MARGIN_V + inset_top
		margin_bottom = BASE_MARGIN_V + inset_bottom

	_safe_margin.add_theme_constant_override("margin_left", margin_left)
	_safe_margin.add_theme_constant_override("margin_right", margin_right)
	_safe_margin.add_theme_constant_override("margin_top", margin_top)
	_safe_margin.add_theme_constant_override("margin_bottom", margin_bottom)
