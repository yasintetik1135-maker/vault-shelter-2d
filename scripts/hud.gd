extends CanvasLayer

## Safe-area aware dark-metal pixel HUD for Vault Shelter 2D (Phase 2).
## Includes top resource/FPS bar, vertical stacked banners, bottom-right "İNŞA ET" + build drawer,
## Room Inspector (Upgrade, Rush, Demolish), and compact Dweller Card (5 stats + vitals).

signal build_room_chosen(room_id: String)
signal build_cancelled()
signal upgrade_requested()
signal rush_requested()
signal demolish_requested()
signal inspector_closed()

@onready var _safe_margin: MarginContainer = $SafeAreaMargin
@onready var _energy_bar: ProgressBar = %EnergyBar
@onready var _energy_label: Label = %EnergyValue
@onready var _water_bar: ProgressBar = %WaterBar
@onready var _water_label: Label = %WaterValue
@onready var _food_bar: ProgressBar = %FoodBar
@onready var _food_label: Label = %FoodValue
@onready var _caps_label: Label = %CapsValue
@onready var _dwellers_label: Label = %DwellersValue
@onready var _fps_label: Label = %FpsValue

@onready var _toast_panel: PanelContainer = %ToastPanel
@onready var _toast_label: Label = %ToastLabel
@onready var _build_banner: PanelContainer = %BuildModeBanner
@onready var _build_banner_label: Label = %BuildModeLabel

@onready var _build_drawer: PanelContainer = %BuildDrawer
@onready var _build_cards_box: HBoxContainer = %BuildCardsBox
@onready var _build_toggle_btn: Button = %BuildToggleButton

@onready var _inspector_panel: PanelContainer = %InspectorPanel
@onready var _insp_title: Label = %InspectorTitle
@onready var _insp_meta: Label = %InspectorMeta
@onready var _insp_stats: Label = %InspectorStats
@onready var _insp_rush_btn: Button = %RushButton
@onready var _insp_upgrade_btn: Button = %UpgradeButton
@onready var _insp_demolish_btn: Button = %DemolishButton
@onready var _insp_close_btn: Button = %CloseInspectorButton

@onready var _dweller_panel: PanelContainer = %DwellerCardPanel
@onready var _dw_portrait: TextureRect = %DwellerPortrait
@onready var _dw_name_lbl: Label = %DwellerNameLabel
@onready var _dw_vitals_lbl: Label = %DwellerVitalsLabel
@onready var _dw_stats_box: HBoxContainer = %DwellerStatsBox
@onready var _dw_close_btn: Button = %CloseDwellerButton

var _fps_timer: float = 0.0
var _toast_timer: float = 0.0
var _vault_manager: VaultManager = null
var _active_build_room: String = ""
var _current_caps: int = 0

const BASE_MARGIN_H: int = 14
const BASE_MARGIN_V: int = 10


func _ready() -> void:
	_apply_safe_area_margins()
	get_viewport().size_changed.connect(_apply_safe_area_margins)

	_build_toggle_btn.pressed.connect(_on_build_toggle_pressed)
	_insp_rush_btn.pressed.connect(func(): rush_requested.emit())
	_insp_upgrade_btn.pressed.connect(func(): upgrade_requested.emit())
	_insp_demolish_btn.pressed.connect(func(): demolish_requested.emit())
	_insp_close_btn.pressed.connect(func():
		_inspector_panel.visible = false
		inspector_closed.emit()
	)
	_dw_close_btn.pressed.connect(func():
		_dweller_panel.visible = false
		inspector_closed.emit()
	)

	_toast_panel.visible = false
	_build_banner.visible = false
	_build_drawer.visible = false
	_inspector_panel.visible = false
	_dweller_panel.visible = false
	_refresh_fps()


func bind_vault_manager(manager: VaultManager) -> void:
	_vault_manager = manager
	_rebuild_drawer_cards()


func _process(delta: float) -> void:
	_fps_timer += delta
	if _fps_timer >= 0.25:
		_fps_timer = 0.0
		_refresh_fps()

	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0:
			_toast_panel.visible = false


func update_state(state: Dictionary) -> void:
	var e: int = int(state.get("energy", 0))
	var e_max: int = max(1, int(state.get("energy_max", 100)))
	var w: int = int(state.get("water", 0))
	var w_max: int = max(1, int(state.get("water_max", 100)))
	var f: int = int(state.get("food", 0))
	var f_max: int = max(1, int(state.get("food_max", 100)))
	_current_caps = int(state.get("caps", 0))
	var dw: int = int(state.get("dwellers", 0))
	var dw_max: int = max(1, int(state.get("dwellers_max", 6)))

	_energy_bar.max_value = e_max
	_energy_bar.value = clamp(e, 0, e_max)
	_energy_label.text = "%d/%d" % [e, e_max]

	_water_bar.max_value = w_max
	_water_bar.value = clamp(w, 0, w_max)
	_water_label.text = "%d/%d" % [w, w_max]

	_food_bar.max_value = f_max
	_food_bar.value = clamp(f, 0, f_max)
	_food_label.text = "%d/%d" % [f, f_max]

	_caps_label.text = str(_current_caps)
	_dwellers_label.text = "%d/%d" % [dw, dw_max]

	if _build_drawer.visible:
		_rebuild_drawer_cards()


func show_room_inspector(room: VaultRoom) -> void:
	if room == null:
		_inspector_panel.visible = false
		return

	_build_drawer.visible = false
	_dweller_panel.visible = false
	_inspector_panel.visible = true

	var rname: String = str(room.room_def.get("name", room.room_id))
	var occ_count: int = _vault_manager.get_room_occupants(room).size() if _vault_manager != null else 0
	var max_occ: int = room.get_max_dwellers()
	var occ_txt: String = "  •  SAKİN: %d/%d" % [occ_count, max_occ] if max_occ > 0 else ""

	_insp_title.text = rname.to_upper()
	_insp_meta.text = "SEVİYE %d/%d  •  %dx  •  KAT %d%s" % [
		room.level,
		room.get_max_level(),
		room.width_cells,
		room.floor_idx + 1,
		occ_txt,
	]
	_insp_stats.text = room.get_stat_summary()

	# Rush button for production rooms
	if room.is_production_room():
		_insp_rush_btn.visible = true
		var risk: int = _vault_manager.get_room_rush_risk(room) if _vault_manager != null else 25
		var active_workers: int = _vault_manager.get_room_active_workers(room).size() if _vault_manager != null else 0
		_insp_rush_btn.text = "HIZLANDIR (%%%d RİSK)" % risk
		_insp_rush_btn.disabled = room.fire_active or (not room.is_powered) or active_workers <= 0
	else:
		_insp_rush_btn.visible = false

	var upg_cost: int = room.get_upgrade_cost()
	if upg_cost < 0:
		_insp_upgrade_btn.text = "MAKS. SEVİYE"
		_insp_upgrade_btn.disabled = true
	else:
		_insp_upgrade_btn.text = "YÜKSELT (%d)" % upg_cost
		_insp_upgrade_btn.disabled = _current_caps < upg_cost

	var can_demolish: bool = bool(room.room_def.get("destructible", true))
	if _vault_manager != null:
		var check: Dictionary = _vault_manager.can_demolish_room(room)
		can_demolish = bool(check.get("ok", false))
	if not can_demolish:
		_insp_demolish_btn.text = "YIKILAMAZ"
		_insp_demolish_btn.disabled = true
	else:
		_insp_demolish_btn.text = "YIK (+%d)" % room.get_refund_caps()
		_insp_demolish_btn.disabled = false


func show_dweller_card(dweller: PixelDweller) -> void:
	if dweller == null:
		_dweller_panel.visible = false
		return

	_build_drawer.visible = false
	_inspector_panel.visible = false
	_dweller_panel.visible = true

	# Portrait cropped to Frame 0 of dweller's sprite sheet
	var sheet: Texture2D = load("res://assets/sprites/dweller_sheet_%d.png" % dweller.variant_index)
	if sheet != null:
		var atlas := AtlasTexture.new()
		atlas.atlas = sheet
		atlas.region = Rect2(0.0, 0.0, 16.0, 28.0)
		_dw_portrait.texture = atlas

	_dw_name_lbl.text = "%s  •  %s" % [dweller.dweller_name.to_upper(), dweller.get_task_label()]
	_dw_vitals_lbl.text = "CAN: %d/%d   •   MUTLULUK: %%%d   •   RADYASYON: %%%d   (Taşımak için basılı tut)" % [
		int(round(dweller.hp)),
		int(round(dweller.max_hp)),
		int(round(dweller.happiness)),
		int(round(dweller.radiation)),
	]

	for child in _dw_stats_box.get_children():
		child.queue_free()

	var stat_items: Array = [
		["GÜÇ", "S", Color(0.85, 0.58, 0.30, 1.0)],
		["ALGI", "P", Color(0.37, 0.58, 0.64, 1.0)],
		["ÇEV", "A", Color(0.40, 0.56, 0.38, 1.0)],
		["DAY", "E", Color(0.68, 0.42, 0.32, 1.0)],
		["ŞANS", "L", Color(0.76, 0.64, 0.38, 1.0)],
	]
	for item in stat_items:
		var lbl_name: String = item[0]
		var key: String = item[1]
		var col: Color = item[2]
		var val: int = dweller.get_stat(key)

		var col_box := VBoxContainer.new()
		col_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col_box.add_theme_constant_override("separation", 2)

		var top_lbl := Label.new()
		top_lbl.text = "%s: %d" % [lbl_name, val]
		top_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		top_lbl.add_theme_font_size_override("font_size", 11)
		top_lbl.add_theme_color_override("font_color", col)
		col_box.add_child(top_lbl)

		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(54, 7)
		bar.max_value = 10
		bar.value = clamp(val, 0, 10)
		bar.show_percentage = false
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color(0.055, 0.067, 0.086, 0.96)
		var fill := StyleBoxFlat.new()
		fill.bg_color = col
		bar.add_theme_stylebox_override("background", bg)
		bar.add_theme_stylebox_override("fill", fill)
		col_box.add_child(bar)

		_dw_stats_box.add_child(col_box)


func close_overlays() -> void:
	_inspector_panel.visible = false
	_dweller_panel.visible = false
	if _build_drawer.visible:
		_build_drawer.visible = false
		if _active_build_room.is_empty():
			_build_toggle_btn.text = "İNŞA ET"


func set_active_build_mode(room_id: String) -> void:
	_active_build_room = room_id
	if room_id.is_empty():
		_build_banner.visible = false
		_build_toggle_btn.text = "İNŞA ET"
	else:
		_build_drawer.visible = false
		_inspector_panel.visible = false
		_dweller_panel.visible = false
		var rname: String = room_id
		if _vault_manager != null and _vault_manager.rooms_defs.has(room_id):
			rname = str(_vault_manager.rooms_defs[room_id].get("name", room_id))
		_build_banner_label.text = "İNŞA MODU: %s — Uygun boş kayaya dokun" % rname
		_build_banner.visible = true
		_build_toggle_btn.text = "İPTAL"


func show_toast(text: String) -> void:
	_toast_label.text = text
	_toast_panel.visible = true
	_toast_timer = 2.8


func _on_build_toggle_pressed() -> void:
	if not _active_build_room.is_empty():
		build_cancelled.emit()
		return

	_inspector_panel.visible = false
	_dweller_panel.visible = false
	_build_drawer.visible = not _build_drawer.visible
	if _build_drawer.visible:
		_rebuild_drawer_cards()
		_build_toggle_btn.text = "KAPAT"
	else:
		_build_toggle_btn.text = "İNŞA ET"


func _rebuild_drawer_cards() -> void:
	if _vault_manager == null or _build_cards_box == null:
		return

	for child in _build_cards_box.get_children():
		child.queue_free()

	var caps_tex: Texture2D = load("res://assets/sprites/icon_caps.png")

	for def in _vault_manager.get_buildable_room_defs():
		var rid: String = str(def.get("id", ""))
		var rname: String = str(def.get("name", rid))
		var art: Dictionary = def.get("art", {})
		var sprite_path: String = str(art.get("sprite", ""))
		var frames: int = max(1, int(art.get("frames", 1)))
		var cost_info: Dictionary = _vault_manager.get_room_build_cost(rid, 0)
		var base_cost: int = int(cost_info["room_cost"])

		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.size_flags_vertical = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 88)
		btn.text = ""

		var style_normal := StyleBoxFlat.new()
		style_normal.bg_color = Color(0.11, 0.133, 0.172, 0.96)
		style_normal.border_width_left = 2
		style_normal.border_width_top = 2
		style_normal.border_width_right = 2
		style_normal.border_width_bottom = 2
		style_normal.border_color = Color(0.32, 0.38, 0.46, 0.95)
		style_normal.content_margin_left = 6
		style_normal.content_margin_right = 6
		style_normal.content_margin_top = 6
		style_normal.content_margin_bottom = 6

		var style_hover := style_normal.duplicate()
		style_hover.bg_color = Color(0.165, 0.20, 0.25, 0.98)
		style_hover.border_color = Color(0.949, 0.714, 0.427, 0.95)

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
			thumb.custom_minimum_size = Vector2(54, 36)
			thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vbox.add_child(thumb)

		var name_lbl := Label.new()
		name_lbl.text = rname
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.add_theme_font_size_override("font_size", 11)
		name_lbl.add_theme_color_override("font_color", Color(0.88, 0.86, 0.82, 1.0))
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(name_lbl)

		var cost_row := HBoxContainer.new()
		cost_row.alignment = BoxContainer.ALIGNMENT_CENTER
		cost_row.add_theme_constant_override("separation", 4)
		cost_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vbox.add_child(cost_row)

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
		cost_lbl.text = "%d+" % base_cost
		cost_lbl.add_theme_font_size_override("font_size", 11)
		cost_lbl.add_theme_color_override("font_color", Color(0.949, 0.714, 0.427, 1.0))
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
		_fps_label.add_theme_color_override("font_color", Color(0.38, 0.72, 0.45, 1.0))
	elif fps >= 35:
		_fps_label.add_theme_color_override("font_color", Color(0.85, 0.62, 0.28, 1.0))
	else:
		_fps_label.add_theme_color_override("font_color", Color(0.82, 0.32, 0.28, 1.0))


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
