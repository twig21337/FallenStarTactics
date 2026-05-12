extends Node2D

const INTENT_MOVE_COLOR := Color(0.94, 0.82, 0.26, 0.25)
const INTENT_ATTACK_COLOR := Color(0.96, 0.32, 0.28, 0.38)
const INTENT_LINE_COLOR := Color(0.86, 0.46, 0.9, 0.34)
const INTENT_SUMMON_COLOR := Color(0.84, 0.86, 0.93, 0.36)
const TILE_PADDING := 8.0

var grid_manager
var intents_by_unit: Dictionary = {}


func setup(grid_reference) -> void:
	grid_manager = grid_reference
	position = grid_manager.position
	queue_redraw()


func set_intents(intents: Dictionary) -> void:
	intents_by_unit = intents.duplicate(true)
	queue_redraw()


func clear_intents() -> void:
	intents_by_unit.clear()
	queue_redraw()


func _draw() -> void:
	if grid_manager == null:
		return

	for intent in intents_by_unit.values():
		_draw_intent(intent)


func _draw_intent(intent: Dictionary) -> void:
	for tile_variant in intent.get("move_tiles", []):
		_draw_tile_overlay(tile_variant, INTENT_MOVE_COLOR)

	for tile_variant in intent.get("attack_tiles", []):
		_draw_tile_overlay(tile_variant, INTENT_ATTACK_COLOR)

	for tile_variant in intent.get("line_tiles", []):
		_draw_tile_overlay(tile_variant, INTENT_LINE_COLOR)

	for tile_variant in intent.get("summon_tiles", []):
		_draw_tile_overlay(tile_variant, INTENT_SUMMON_COLOR)


func _draw_tile_overlay(tile_variant, color: Color) -> void:
	var tile: Vector2i = tile_variant
	var rect := Rect2(
		Vector2(tile.x * grid_manager.tile_size, tile.y * grid_manager.tile_size) + Vector2.ONE * TILE_PADDING,
		Vector2.ONE * (grid_manager.tile_size - (TILE_PADDING * 2.0))
	)
	draw_rect(rect, color, true)
	draw_rect(rect, color.darkened(0.45), false, 2.0)
