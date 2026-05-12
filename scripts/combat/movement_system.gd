extends Node2D

const CARDINAL_DIRECTIONS := [
	Vector2i.LEFT,
	Vector2i.RIGHT,
	Vector2i.UP,
	Vector2i.DOWN
]
const HIGHLIGHT_COLOR := Color(0.32, 0.92, 0.68, 0.28)
const SELECTED_COLOR := Color(0.98, 0.95, 0.48, 0.42)
const TARGET_COLOR := Color(0.92, 0.18, 0.95, 0.48)
const HIGHLIGHT_OUTLINE_COLOR := Color(0.1, 0.15, 0.1, 0.85)
const TARGET_OUTLINE_COLOR := Color(0.98, 0.78, 1.0, 0.95)
const TILE_PADDING := 6.0

var grid_manager
var turn_manager
var actors_by_tile: Dictionary = {}
var selected_actor = null
var selected_tile: Variant = null
var reachable_tiles: Dictionary = {}
var targetable_tiles: Dictionary = {}


func setup(grid_reference, actor_lookup: Dictionary, turn_manager_reference) -> void:
	grid_manager = grid_reference
	turn_manager = turn_manager_reference
	position = grid_manager.position
	update_actor_lookup(actor_lookup)


func update_actor_lookup(actor_lookup: Dictionary) -> void:
	actors_by_tile = actor_lookup.duplicate()
	queue_redraw()


func select_actor(actor) -> void:
	if actor == null:
		clear_selection()
		return
	if turn_manager == null or not turn_manager.can_player_control_unit(actor):
		clear_selection()
		return
	if actor.move_used and actor.action_used:
		clear_selection()
		return

	selected_actor = actor
	selected_tile = actor.grid_position
	reachable_tiles = {} if actor.move_used else _compute_reachable_tiles(actor)
	queue_redraw()


func clear_selection() -> void:
	selected_actor = null
	selected_tile = null
	reachable_tiles.clear()
	targetable_tiles.clear()
	queue_redraw()


func has_selection() -> bool:
	return selected_actor != null


func sync_actor_state() -> void:
	if selected_actor != null and selected_actor.move_used and selected_actor.action_used:
		clear_selection()
	queue_redraw()


func is_tile_reachable(coordinates: Vector2i) -> bool:
	return reachable_tiles.has(coordinates)


func set_targetable_tiles(tiles: Array) -> void:
	targetable_tiles.clear()
	for tile_variant in tiles:
		var tile: Vector2i = tile_variant
		targetable_tiles[tile] = true
	queue_redraw()


func clear_targetable_tiles() -> void:
	targetable_tiles.clear()
	queue_redraw()


func try_handle_click(coordinates: Vector2i) -> Dictionary:
	if grid_manager == null or not grid_manager.is_in_bounds(coordinates):
		return {"handled": false}
	if turn_manager == null or turn_manager.current_phase != turn_manager.Phase.PLAYER:
		clear_selection()
		return {"handled": false}

	var actor = actors_by_tile.get(coordinates, null)
	if actor != null and actor.team == "hero" and not actor.move_used:
		select_actor(actor)
		return {"handled": true, "action": "selected", "actor": actor}
	if actor != null and actor.team == "hero":
		select_actor(actor)
		return {"handled": true, "action": "selected", "actor": actor}

	if selected_actor != null and is_tile_reachable(coordinates):
		var previous_tile: Vector2i = selected_actor.grid_position
		selected_actor.move_to_grid(grid_manager.grid_to_world(coordinates), coordinates)
		selected_actor.move_used = true
		grid_manager.clear_occupant(previous_tile)
		grid_manager.set_occupant(coordinates, selected_actor.get_occupancy_data())
		actors_by_tile.erase(previous_tile)
		actors_by_tile[coordinates] = selected_actor
		selected_tile = coordinates
		reachable_tiles.clear()
		queue_redraw()
		return {"handled": true, "action": "moved", "actor": selected_actor, "from": previous_tile, "to": coordinates}

	if selected_actor != null:
		clear_selection()
		return {"handled": true, "action": "cleared"}

	return {"handled": false}


func _compute_reachable_tiles(actor) -> Dictionary:
	var best_costs: Dictionary = {}
	var frontier: Array = [{
		"tile": actor.grid_position,
		"cost": 0
	}]
	best_costs[actor.grid_position] = 0

	while not frontier.is_empty():
		frontier.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["cost"]) < int(b["cost"]))
		var current: Dictionary = frontier.pop_front()
		var current_tile: Vector2i = current["tile"]
		var current_cost: int = int(current["cost"])

		if current_cost > actor.get_stat("move"):
			continue

		for direction in CARDINAL_DIRECTIONS:
			var next_tile: Vector2i = current_tile + direction
			if not grid_manager.is_in_bounds(next_tile):
				continue

			var step_cost: int = grid_manager.get_movement_cost(next_tile)
			if step_cost < 0:
				continue

			var occupant: Dictionary = grid_manager.get_occupant(next_tile)
			if not occupant.is_empty() and String(occupant.get("team", "")) == "enemy":
				continue

			var total_cost: int = current_cost + step_cost
			if total_cost > actor.get_stat("move"):
				continue

			var previous_best := int(best_costs.get(next_tile, 999999))
			if total_cost >= previous_best:
				continue

			best_costs[next_tile] = total_cost
			frontier.push_back({
				"tile": next_tile,
				"cost": total_cost
			})

	best_costs.erase(actor.grid_position)

	var reachable: Dictionary = {}
	for tile in best_costs.keys():
		var occupant: Dictionary = grid_manager.get_occupant(tile)
		if occupant.is_empty():
			reachable[tile] = best_costs[tile]

	return reachable


func _draw() -> void:
	if grid_manager == null:
		return

	if selected_tile != null:
		_draw_tile_overlay(selected_tile, SELECTED_COLOR, HIGHLIGHT_OUTLINE_COLOR)

	for tile in reachable_tiles.keys():
		_draw_tile_overlay(tile, HIGHLIGHT_COLOR, HIGHLIGHT_OUTLINE_COLOR)

	for tile in targetable_tiles.keys():
		_draw_tile_overlay(tile, TARGET_COLOR, TARGET_OUTLINE_COLOR)


func _draw_tile_overlay(coordinates: Vector2i, color: Color, outline_color: Color) -> void:
	var rect := Rect2(
		Vector2(coordinates.x * grid_manager.tile_size, coordinates.y * grid_manager.tile_size) + Vector2.ONE * TILE_PADDING,
		Vector2.ONE * (grid_manager.tile_size - (TILE_PADDING * 2.0))
	)
	draw_rect(rect, color, true)
	draw_rect(rect, outline_color, false, 3.0)
