extends Node2D
class_name RockBackground

## Deterministic multi-variation subterranean rock background.
## Leaves Floor 0 left of the Vault Blast Door (x < 100, y < 648) open to the wasteland surface road.
## Uses organic staggered rock strata transitions and smooth gradual depth darkening (no straight seam).

const TILE_SIZE: float = 384.0  # 128px native * 3x pixel scale
const VAULT_DOOR_X: float = 100.0
const HILL_TOP_Y: float = 468.0
const ROAD_BASE_Y: float = 648.0

const MIN_X: float = -2972.0
const MAX_X: float = 4324.0
const MAX_Y: float = 3540.0

var _upper_tiles: Array[Texture2D] = []
var _deep_tiles: Array[Texture2D] = []


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for i in range(4):
		_upper_tiles.append(load("res://assets/sprites/rock_tile_%d.png" % i))
		_deep_tiles.append(load("res://assets/sprites/rock_deep_%d.png" % i))
	queue_redraw()


func _tile_variant(tx: int, ty: int) -> int:
	var h: int = (tx * 73856093) ^ (ty * 19349663) ^ 0x5A3C
	return absi(h) % 4


func _draw() -> void:
	if _upper_tiles.size() < 4 or _deep_tiles.size() < 4:
		return

	# 1. Floor 0 rock strip ONLY under the hilltop (x >= VAULT_DOOR_X, y = HILL_TOP_Y..ROAD_BASE_Y)
	var strip_h: float = ROAD_BASE_Y - HILL_TOP_Y
	var cols_top: int = int(ceil((MAX_X - VAULT_DOOR_X) / TILE_SIZE))
	for cx in range(cols_top):
		var x: float = VAULT_DOOR_X + float(cx) * TILE_SIZE
		var tex: Texture2D = _upper_tiles[_tile_variant(cx + 100, 0)]
		var src_h: float = (strip_h / TILE_SIZE) * 128.0
		draw_texture_rect_region(tex, Rect2(x, HILL_TOP_Y, TILE_SIZE, strip_h), Rect2(0.0, 0.0, 128.0, src_h))

	# 2. Full-width subterranean rock below ROAD_BASE_Y with organic jagged upper->deep strata blend
	var cols_full: int = int(ceil((MAX_X - MIN_X) / TILE_SIZE))
	var rows_full: int = int(ceil((MAX_Y - ROAD_BASE_Y) / TILE_SIZE))
	for ry in range(rows_full):
		var y: float = ROAD_BASE_Y + float(ry) * TILE_SIZE
		for cx in range(cols_full):
			var x: float = MIN_X + float(cx) * TILE_SIZE
			var v: int = _tile_variant(cx, ry + 1)
			# Staggered transition: row 0 is upper, row 1 mixes upper/deep organically, row 2+ is deep
			var use_deep: bool = ry >= 2 or (ry == 1 and ((cx * 3 + v) % 2 == 0))
			var tex: Texture2D = _deep_tiles[v] if use_deep else _upper_tiles[v]
			draw_texture_rect(tex, Rect2(x, y, TILE_SIZE, TILE_SIZE), false)

			# Soft jagged rock-edge overlap on the transition row to break up any straight horizontal seam
			if ry == 1 and use_deep:
				for seg in range(4):
					var sx: float = x + float(seg) * 96.0
					var jag_h: float = 18.0 + float((cx + seg * 7) % 4) * 12.0
					draw_rect(Rect2(sx, y - jag_h * 0.5, 96.0, jag_h), Color(0.08, 0.06, 0.06, 0.28), true)

	# 3. Smooth multi-band gradual depth darkening (16 thin bands -> completely seamless gradient)
	var grad_start: float = ROAD_BASE_Y + 120.0
	var grad_end: float = MAX_Y
	var bands: int = 16
	var band_h: float = (grad_end - grad_start) / float(bands)
	for b in range(bands):
		var t: float = float(b) / float(bands - 1)
		var alpha: float = clampf(t * t * 0.42, 0.0, 0.44)
		if alpha > 0.005:
			draw_rect(Rect2(MIN_X, grad_start + float(b) * band_h, MAX_X - MIN_X, band_h + 1.0), Color(0.03, 0.025, 0.025, alpha), true)
