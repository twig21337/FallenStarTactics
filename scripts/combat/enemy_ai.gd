extends Node

const CARDINAL_DIRECTIONS := [
	Vector2i.LEFT,
	Vector2i.RIGHT,
	Vector2i.UP,
	Vector2i.DOWN
]


func choose_intents(enemy_actors: Array, hero_actors: Array, grid_manager, actors_by_tile: Dictionary) -> Dictionary:
	var intents: Dictionary = {}
	for enemy in enemy_actors:
		if enemy == null or enemy.is_defeated():
			continue

		var unit_data: Dictionary = DataRegistry.get_unit(enemy.unit_id)
		var intent_rules: Dictionary = unit_data.get("intent_rules", {})
		match String(intent_rules.get("type", "")):
			"crawler":
				intents[enemy.unit_id] = _choose_crawler_intent(enemy, hero_actors, grid_manager, actors_by_tile)
			"brute":
				intents[enemy.unit_id] = _choose_brute_intent_with_occupancy(enemy, hero_actors, grid_manager, actors_by_tile)
			"spitter":
				intents[enemy.unit_id] = _choose_spitter_intent_with_occupancy(enemy, hero_actors, grid_manager, actors_by_tile)
			"marrow_knight":
				intents[enemy.unit_id] = _choose_marrow_knight_intent(enemy, hero_actors, grid_manager, actors_by_tile)
	return intents


func get_reachable_move_tiles(origin: Vector2i, move_points: int, grid_manager, actors_by_tile: Dictionary) -> Array:
	return _get_reachable_move_tiles(origin, move_points, grid_manager, actors_by_tile)


func distance_to_nearest_hero(origin: Vector2i, hero_actors: Array) -> int:
	return _distance_to_nearest_hero(origin, hero_actors)


func _choose_crawler_intent(enemy, hero_actors: Array, grid_manager, actors_by_tile: Dictionary) -> Dictionary:
	var isolated_heroes: Array = []
	var candidates: Array = []
	for hero in hero_actors:
		if hero == null or hero.is_defeated():
			continue
		candidates.append(hero)
		if hero.has_tactical_state("isolated"):
			isolated_heroes.append(hero)

	var target = _select_lowest_hp_hero(isolated_heroes if not isolated_heroes.is_empty() else candidates)
	var move_tile: Vector2i = enemy.grid_position
	if target != null:
		move_tile = _get_best_move_toward(enemy.grid_position, target.grid_position, enemy.get_stat("move"), grid_manager, actors_by_tile)

	var attack_tiles: Array = []
	if target != null and _is_adjacent(move_tile, target.grid_position):
		attack_tiles.append(target.grid_position)

	return {
		"type": "crawler",
		"unit_id": enemy.unit_id,
		"source_tile": enemy.grid_position,
		"move_tiles": [] if move_tile == enemy.grid_position else [move_tile],
		"move_destination": move_tile,
		"attack_tiles": attack_tiles,
		"target_unit_id": "" if target == null else target.unit_id
	}


func _choose_brute_intent(enemy, hero_actors: Array, grid_manager) -> Dictionary:
	return _choose_brute_intent_with_occupancy(enemy, hero_actors, grid_manager, {})


func _choose_brute_intent_with_occupancy(enemy, hero_actors: Array, grid_manager, actors_by_tile: Dictionary) -> Dictionary:
	var best_target = null
	var best_score: int = -1
	var best_tiles: Array = []

	for hero in hero_actors:
		if hero == null or hero.is_defeated():
			continue

		var horizontal_tiles := _filter_in_bounds_tiles([
			hero.grid_position + Vector2i.LEFT,
			hero.grid_position,
			hero.grid_position + Vector2i.RIGHT
		], grid_manager)
		var vertical_tiles := _filter_in_bounds_tiles([
			hero.grid_position + Vector2i.UP,
			hero.grid_position,
			hero.grid_position + Vector2i.DOWN
		], grid_manager)

		for candidate_tiles in [horizontal_tiles, vertical_tiles]:
			var score: int = _count_heroes_on_tiles(hero_actors, candidate_tiles)
			if score > best_score:
				best_score = score
				best_target = hero
				best_tiles = candidate_tiles

	var move_tile: Vector2i = enemy.grid_position
	if best_target != null:
		move_tile = _get_best_move_toward(enemy.grid_position, best_target.grid_position, enemy.get_stat("move"), grid_manager, actors_by_tile)

	return {
		"type": "brute",
		"unit_id": enemy.unit_id,
		"source_tile": enemy.grid_position,
		"move_tiles": [] if move_tile == enemy.grid_position else [move_tile],
		"move_destination": move_tile,
		"attack_tiles": best_tiles,
		"target_unit_id": "" if best_target == null else best_target.unit_id
	}


func _choose_spitter_intent(enemy, hero_actors: Array, grid_manager) -> Dictionary:
	return _choose_spitter_intent_with_occupancy(enemy, hero_actors, grid_manager, {})


func _choose_spitter_intent_with_occupancy(enemy, hero_actors: Array, grid_manager, actors_by_tile: Dictionary) -> Dictionary:
	var best_line: Array = []
	var best_score: int = -1
	var best_move_tile: Vector2i = enemy.grid_position

	for candidate_tile_variant in _get_reachable_move_tiles(enemy.grid_position, enemy.get_stat("move"), grid_manager, actors_by_tile):
		var candidate_tile: Vector2i = candidate_tile_variant
		for direction in CARDINAL_DIRECTIONS:
			var line_tiles := _get_line_tiles(candidate_tile, direction, grid_manager)
			var score: int = _count_heroes_on_tiles(hero_actors, line_tiles)
			if score > best_score:
				best_score = score
				best_line = line_tiles
				best_move_tile = candidate_tile
			elif score == best_score and score >= 0:
				var current_distance := _distance_to_nearest_hero(candidate_tile, hero_actors)
				var best_distance := _distance_to_nearest_hero(best_move_tile, hero_actors)
				if current_distance < best_distance:
					best_line = line_tiles
					best_move_tile = candidate_tile

	return {
		"type": "spitter",
		"unit_id": enemy.unit_id,
		"source_tile": enemy.grid_position,
		"move_tiles": [] if best_move_tile == enemy.grid_position else [best_move_tile],
		"move_destination": best_move_tile,
		"line_tiles": best_line,
		"attack_tiles": best_line
	}


func _choose_marrow_knight_intent(enemy, hero_actors: Array, grid_manager, actors_by_tile: Dictionary) -> Dictionary:
	var isolated_heroes: Array = []
	var living_heroes: Array = []
	for hero in hero_actors:
		if hero == null or hero.is_defeated():
			continue
		living_heroes.append(hero)
		if hero.has_tactical_state("isolated"):
			isolated_heroes.append(hero)

	var last_ability_id := String(enemy.get_runtime_flag("last_intent_ability", ""))
	if not isolated_heroes.is_empty():
		return _build_marrow_punish_intent(enemy, isolated_heroes, grid_manager, actors_by_tile)

	var cycle_index: int = int(enemy.get_runtime_flag("intent_cycle_index", 0))
	if cycle_index % 2 == 0 and last_ability_id != "marrow_raise_bone_wall":
		return _build_marrow_wall_intent(enemy, living_heroes, grid_manager, actors_by_tile)
	return _build_marrow_cleave_intent(enemy, living_heroes, grid_manager)


func _select_lowest_hp_hero(heroes: Array):
	var best_hero = null
	for hero in heroes:
		if best_hero == null or hero.current_hp < best_hero.current_hp:
			best_hero = hero
	return best_hero


func _build_marrow_punish_intent(enemy, isolated_heroes: Array, grid_manager, actors_by_tile: Dictionary) -> Dictionary:
	var target = _select_lowest_hp_hero(isolated_heroes)
	var move_tile: Vector2i = enemy.grid_position
	if target != null:
		move_tile = _get_best_move_toward(enemy.grid_position, target.grid_position, enemy.get_stat("move"), grid_manager, actors_by_tile)

	var attack_tiles: Array = []
	if target != null and _is_adjacent(move_tile, target.grid_position):
		attack_tiles.append(target.grid_position)

	return {
		"type": "marrow_knight",
		"ability_id": "marrow_punish_the_lone",
		"unit_id": enemy.unit_id,
		"source_tile": enemy.grid_position,
		"move_tiles": [] if move_tile == enemy.grid_position else [move_tile],
		"move_destination": move_tile,
		"attack_tiles": attack_tiles,
		"target_unit_id": "" if target == null else target.unit_id
	}


func _build_marrow_cleave_intent(enemy, hero_actors: Array, grid_manager) -> Dictionary:
	var target = _select_lowest_hp_hero(hero_actors)
	var direction := Vector2i.LEFT
	if target != null:
		direction = _get_primary_direction(enemy.grid_position, target.grid_position)

	var attack_tiles := _get_cleave_tiles(enemy.grid_position, direction, grid_manager)
	return {
		"type": "marrow_knight",
		"ability_id": "marrow_bone_cleave",
		"unit_id": enemy.unit_id,
		"source_tile": enemy.grid_position,
		"attack_tiles": attack_tiles,
		"target_unit_id": "" if target == null else target.unit_id
	}


func _build_marrow_wall_intent(enemy, hero_actors: Array, grid_manager, actors_by_tile: Dictionary) -> Dictionary:
	var summon_tiles: Array = []
	var candidate_tiles: Array = []
	var target = _select_lowest_hp_hero(hero_actors)
	if target != null:
		var direction := _get_primary_direction(enemy.grid_position, target.grid_position)
		candidate_tiles = _get_wall_candidate_tiles(enemy.grid_position, direction)
	else:
		candidate_tiles = _get_wall_candidate_tiles(enemy.grid_position, Vector2i.LEFT)

	for tile in candidate_tiles:
		if summon_tiles.size() >= 2:
			break
		if not grid_manager.is_in_bounds(tile):
			continue
		if grid_manager.is_occupied(tile):
			continue
		if String(grid_manager.get_tile_data(tile).get("terrain_id", "")) == "bone_wall":
			continue
		if grid_manager.get_movement_cost(tile) < 0:
			continue
		summon_tiles.append(tile)

	return {
		"type": "marrow_knight",
		"ability_id": "marrow_raise_bone_wall",
		"unit_id": enemy.unit_id,
		"source_tile": enemy.grid_position,
		"summon_tiles": summon_tiles,
		"attack_tiles": summon_tiles,
		"target_unit_id": "" if target == null else target.unit_id
	}


func _get_step_toward(origin: Vector2i, target: Vector2i, move_points: int, grid_manager, actors_by_tile: Dictionary) -> Vector2i:
	var goal_tiles: Array = _get_goal_tiles_near_target(target, grid_manager, actors_by_tile)
	var path_to_target: Array = _find_path_to_any_goal(origin, goal_tiles, grid_manager, actors_by_tile)
	if not path_to_target.is_empty():
		var current_tile: Vector2i = origin
		var spent_move: int = 0
		for step_variant in path_to_target:
			var step_tile: Vector2i = step_variant
			var step_cost: int = grid_manager.get_movement_cost(step_tile)
			if step_cost < 0 or spent_move + step_cost > move_points:
				break
			current_tile = step_tile
			spent_move += step_cost
		if current_tile != origin:
			return current_tile

	var reachable_tiles: Array = _get_reachable_move_tiles(origin, move_points, grid_manager, actors_by_tile)
	var best_tile: Vector2i = origin
	var best_distance: int = _estimate_path_distance(origin, target, grid_manager, actors_by_tile)
	var best_travel_distance: int = 0

	for tile_variant in reachable_tiles:
		var candidate: Vector2i = tile_variant
		var distance: int = _estimate_path_distance(candidate, target, grid_manager, actors_by_tile)
		var travel_distance: int = absi(candidate.x - origin.x) + absi(candidate.y - origin.y)
		if distance < best_distance:
			best_distance = distance
			best_tile = candidate
			best_travel_distance = travel_distance
		elif distance == best_distance and travel_distance > best_travel_distance:
			best_tile = candidate
			best_travel_distance = travel_distance

	return best_tile


func _get_best_move_toward(origin: Vector2i, target: Vector2i, move_points: int, grid_manager, actors_by_tile: Dictionary) -> Vector2i:
	return _get_step_toward(origin, target, move_points, grid_manager, actors_by_tile)


func _get_reachable_move_tiles(origin: Vector2i, move_points: int, grid_manager, actors_by_tile: Dictionary) -> Array:
	var best_costs: Dictionary = {origin: 0}
	var frontier: Array = [{"tile": origin, "cost": 0}]

	while not frontier.is_empty():
		frontier.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["cost"]) < int(b["cost"]))
		var current: Dictionary = frontier.pop_front()
		var current_tile: Vector2i = current["tile"]
		var current_cost: int = int(current["cost"])

		for direction in CARDINAL_DIRECTIONS:
			var next_tile: Vector2i = current_tile + direction
			if not grid_manager.is_in_bounds(next_tile):
				continue

			var step_cost: int = grid_manager.get_movement_cost(next_tile)
			if step_cost < 0:
				continue

			var occupant = actors_by_tile.get(next_tile, null)
			if occupant != null:
				continue

			var total_cost: int = current_cost + step_cost
			if total_cost > move_points:
				continue

			var previous_best: int = int(best_costs.get(next_tile, 999999))
			if total_cost >= previous_best:
				continue

			best_costs[next_tile] = total_cost
			frontier.push_back({
				"tile": next_tile,
				"cost": total_cost
			})

	var reachable_tiles: Array = best_costs.keys()
	reachable_tiles.erase(origin)
	reachable_tiles.push_front(origin)
	return reachable_tiles


func _distance_to_nearest_hero(origin: Vector2i, hero_actors: Array) -> int:
	var best_distance: int = 999999
	for hero in hero_actors:
		if hero == null or hero.is_defeated():
			continue
		best_distance = min(best_distance, absi(origin.x - hero.grid_position.x) + absi(origin.y - hero.grid_position.y))
	return best_distance


func _estimate_path_distance(origin: Vector2i, target: Vector2i, grid_manager, actors_by_tile: Dictionary) -> int:
	if origin == target:
		return 0

	var visited: Dictionary = {origin: 0}
	var frontier: Array = [origin]

	while not frontier.is_empty():
		var current: Vector2i = frontier.pop_front()
		var current_distance: int = int(visited[current])

		for direction in CARDINAL_DIRECTIONS:
			var next_tile: Vector2i = current + direction
			if not grid_manager.is_in_bounds(next_tile):
				continue
			if visited.has(next_tile):
				continue
			if next_tile != target:
				if grid_manager.get_movement_cost(next_tile) < 0:
					continue
				var occupant = actors_by_tile.get(next_tile, null)
				if occupant != null:
					continue

			var next_distance: int = current_distance + 1
			if next_tile == target:
				return next_distance

			visited[next_tile] = next_distance
			frontier.push_back(next_tile)

	return 999999


func _get_goal_tiles_near_target(target: Vector2i, grid_manager, actors_by_tile: Dictionary) -> Array:
	var goals: Array = []
	for direction in CARDINAL_DIRECTIONS:
		var tile: Vector2i = target + direction
		if not grid_manager.is_in_bounds(tile):
			continue
		if grid_manager.get_movement_cost(tile) < 0:
			continue
		if actors_by_tile.get(tile, null) != null:
			continue
		goals.append(tile)
	return goals


func _find_path_to_target(origin: Vector2i, target: Vector2i, grid_manager, actors_by_tile: Dictionary) -> Array:
	if origin == target:
		return []

	var best_costs: Dictionary = {origin: 0}
	var previous_tiles: Dictionary = {}
	var frontier: Array = [{"tile": origin, "cost": 0}]

	while not frontier.is_empty():
		frontier.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["cost"]) < int(b["cost"]))
		var current: Dictionary = frontier.pop_front()
		var current_tile: Vector2i = current["tile"]
		var current_cost: int = int(current["cost"])

		if current_tile == target:
			break
		if current_cost > int(best_costs.get(current_tile, 999999)):
			continue

		for direction in CARDINAL_DIRECTIONS:
			var next_tile: Vector2i = current_tile + direction
			if not grid_manager.is_in_bounds(next_tile):
				continue

			var step_cost: int = 1 if next_tile == target else grid_manager.get_movement_cost(next_tile)
			if step_cost < 0:
				continue

			if next_tile != target:
				var occupant = actors_by_tile.get(next_tile, null)
				if occupant != null:
					continue

			var total_cost: int = current_cost + step_cost
			if total_cost >= int(best_costs.get(next_tile, 999999)):
				continue

			best_costs[next_tile] = total_cost
			previous_tiles[next_tile] = current_tile
			frontier.push_back({
				"tile": next_tile,
				"cost": total_cost
			})

	if not previous_tiles.has(target):
		return []

	var path: Array = []
	var path_tile: Vector2i = target
	while path_tile != origin:
		path.push_front(path_tile)
		path_tile = previous_tiles[path_tile]
	return path


func _find_path_to_any_goal(origin: Vector2i, goals: Array, grid_manager, actors_by_tile: Dictionary) -> Array:
	var best_path: Array = []
	var best_cost: int = 999999
	for goal_variant in goals:
		var goal: Vector2i = goal_variant
		var path: Array = _find_path_to_target(origin, goal, grid_manager, actors_by_tile)
		if path.is_empty():
			continue
		var path_cost := 0
		for step_variant in path:
			var step_tile: Vector2i = step_variant
			path_cost += max(grid_manager.get_movement_cost(step_tile), 1)
		if path_cost < best_cost:
			best_cost = path_cost
			best_path = path
	return best_path


func _get_primary_direction(origin: Vector2i, target: Vector2i) -> Vector2i:
	var delta: Vector2i = target - origin
	if abs(delta.x) >= abs(delta.y):
		return Vector2i(signi(delta.x) if delta.x != 0 else -1, 0)
	return Vector2i(0, signi(delta.y))


func _get_cleave_tiles(origin: Vector2i, direction: Vector2i, grid_manager) -> Array:
	var tiles: Array = []
	if direction.x != 0:
		tiles = [
			origin + Vector2i(direction.x, -1),
			origin + Vector2i(direction.x, 0),
			origin + Vector2i(direction.x, 1)
		]
	else:
		tiles = [
			origin + Vector2i(-1, direction.y),
			origin + Vector2i(0, direction.y),
			origin + Vector2i(1, direction.y)
		]
	return _filter_in_bounds_tiles(tiles, grid_manager)


func _get_wall_candidate_tiles(origin: Vector2i, direction: Vector2i) -> Array:
	if direction.x != 0:
		return [
			origin + Vector2i(direction.x, -1),
			origin + Vector2i(direction.x, 1),
			origin + Vector2i(direction.x, 0),
			origin + Vector2i(0, -1),
			origin + Vector2i(0, 1)
		]
	return [
		origin + Vector2i(-1, direction.y),
		origin + Vector2i(1, direction.y),
		origin + Vector2i(0, direction.y),
		origin + Vector2i(-1, 0),
		origin + Vector2i(1, 0)
	]


func _get_line_tiles(origin: Vector2i, direction: Vector2i, grid_manager) -> Array:
	var tiles: Array = []
	var current: Vector2i = origin + direction
	while grid_manager.is_in_bounds(current):
		tiles.append(current)
		if grid_manager.blocks_line_of_sight(current):
			break
		current += direction
	return tiles


func _count_heroes_on_tiles(hero_actors: Array, tiles: Array) -> int:
	var score: int = 0
	for hero in hero_actors:
		if hero == null or hero.is_defeated():
			continue
		if hero.grid_position in tiles:
			score += 1
	return score


func _filter_in_bounds_tiles(tiles: Array, grid_manager) -> Array:
	var filtered: Array = []
	for tile in tiles:
		var coordinates: Vector2i = tile
		if grid_manager.is_in_bounds(coordinates):
			filtered.append(coordinates)
	return filtered


func _is_adjacent(a: Vector2i, b: Vector2i) -> bool:
	return absi(a.x - b.x) + absi(a.y - b.y) == 1
