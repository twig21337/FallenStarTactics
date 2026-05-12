extends Node2D

const DEFAULT_GRID_SIZE := Vector2i(8, 8)
const DEFAULT_TILE_SIZE := 50.0
const GRID_LINE_COLOR := Color(0.12, 0.15, 0.19, 1.0)
const OCCUPIED_MARKER_COLOR := Color(0.95, 0.95, 0.98, 0.9)

var grid_size: Vector2i = DEFAULT_GRID_SIZE
var tile_size: float = DEFAULT_TILE_SIZE
var default_terrain_id := "normal"
var terrain_by_tile: Dictionary = {}
var occupied_tiles: Dictionary = {}


func setup_from_encounter(encounter: Dictionary) -> void:
	grid_size = Vector2i(
		int(encounter.get("width", DEFAULT_GRID_SIZE.x)),
		int(encounter.get("height", DEFAULT_GRID_SIZE.y))
	)
	default_terrain_id = String(encounter.get("terrain_id", "normal"))
	terrain_by_tile.clear()
	occupied_tiles.clear()

	for y in range(grid_size.y):
		for x in range(grid_size.x):
			var coordinates := Vector2i(x, y)
			terrain_by_tile[coordinates] = _build_tile_state(default_terrain_id)

	for tile_entry_variant in encounter.get("terrain", []):
		if not (tile_entry_variant is Dictionary):
			push_warning("GridManager: Encounter terrain entry must be a dictionary.")
			continue

		var tile_entry: Dictionary = tile_entry_variant
		var coordinates := Vector2i(int(tile_entry.get("x", -1)), int(tile_entry.get("y", -1)))
		if not is_in_bounds(coordinates):
			push_warning("GridManager: Ignoring out-of-bounds terrain tile %s." % coordinates)
			continue

		var terrain_id := String(tile_entry.get("terrain_id", default_terrain_id))
		terrain_by_tile[coordinates] = _build_tile_state(terrain_id)

	queue_redraw()


func get_tile_data(coordinates: Vector2i) -> Dictionary:
	if not is_in_bounds(coordinates):
		return {}
	return terrain_by_tile.get(coordinates, _build_tile_state(default_terrain_id))


func set_tile_terrain(coordinates: Vector2i, terrain_id: String) -> void:
	if not is_in_bounds(coordinates):
		return
	terrain_by_tile[coordinates] = _build_tile_state(terrain_id)
	queue_redraw()


func get_occupant(coordinates: Vector2i) -> Dictionary:
	return occupied_tiles.get(coordinates, {})


func is_walkable(coordinates: Vector2i) -> bool:
	if not is_in_bounds(coordinates):
		return false
	if occupied_tiles.has(coordinates):
		return false

	var tile_data := get_tile_data(coordinates)
	return bool(tile_data.get("walkable", true))


func get_movement_cost(coordinates: Vector2i) -> int:
	if not is_in_bounds(coordinates):
		return -1

	var tile_data := get_tile_data(coordinates)
	if not bool(tile_data.get("walkable", true)):
		return -1

	match String(tile_data.get("terrain_id", "normal")):
		"mire":
			return 2
		"normal", "fire", "relic":
			return 1
		_:
			return 1


func blocks_line_of_sight(coordinates: Vector2i) -> bool:
	if not is_in_bounds(coordinates):
		return true

	var tile_data := get_tile_data(coordinates)
	return bool(tile_data.get("blocks_los", false))


func is_occupied(coordinates: Vector2i) -> bool:
	return occupied_tiles.has(coordinates)


func set_occupant(coordinates: Vector2i, occupant_data: Dictionary) -> void:
	if not is_in_bounds(coordinates):
		return
	occupied_tiles[coordinates] = occupant_data.duplicate(true)
	queue_redraw()


func clear_occupant(coordinates: Vector2i) -> void:
	if occupied_tiles.erase(coordinates):
		queue_redraw()


func clear_all_occupants() -> void:
	occupied_tiles.clear()
	queue_redraw()


func is_in_bounds(coordinates: Vector2i) -> bool:
	return coordinates.x >= 0 and coordinates.y >= 0 and coordinates.x < grid_size.x and coordinates.y < grid_size.y


func grid_to_world(coordinates: Vector2i) -> Vector2:
	return global_position + Vector2(
		(coordinates.x * tile_size) + (tile_size * 0.5),
		(coordinates.y * tile_size) + (tile_size * 0.5)
	)


func world_to_grid(world_position: Vector2) -> Vector2i:
	var local_position := to_local(world_position)
	return Vector2i(
		int(floor(local_position.x / tile_size)),
		int(floor(local_position.y / tile_size))
	)


func _draw() -> void:
	for y in range(grid_size.y):
		for x in range(grid_size.x):
			var coordinates := Vector2i(x, y)
			var rect := Rect2(Vector2(x * tile_size, y * tile_size), Vector2.ONE * tile_size)
			var tile_data := get_tile_data(coordinates)
			var color := _get_tile_color(tile_data)
			draw_rect(rect, color, true)
			draw_rect(rect, GRID_LINE_COLOR, false, 2.0)

			if occupied_tiles.has(coordinates):
				draw_circle(rect.get_center(), tile_size * 0.18, OCCUPIED_MARKER_COLOR)


func _build_tile_state(terrain_id: String) -> Dictionary:
	var terrain_data := DataRegistry.get_terrain(terrain_id)
	if terrain_data.is_empty():
		push_warning("GridManager: Missing terrain definition for '%s'. Falling back to normal." % terrain_id)
		terrain_data = DataRegistry.get_terrain("normal")

	return {
		"terrain_id": String(terrain_data.get("id", "normal")),
		"name": String(terrain_data.get("name", "Normal Tile")),
		"walkable": bool(terrain_data.get("walkable", true)),
		"blocks_los": bool(terrain_data.get("blocks_los", false)),
		"color": String(terrain_data.get("color", "#4d5f73"))
	}


func _get_tile_color(tile_data: Dictionary) -> Color:
	var color_text := String(tile_data.get("color", "#4d5f73"))
	return Color.from_string(color_text, Color(0.3, 0.37, 0.45, 1.0))
