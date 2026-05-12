extends Node2D

signal combat_finished(victory: bool, result: Dictionary)

const PARTY_HERO_IDS := ["hero_vanguard", "hero_skirmisher", "hero_hexer"]
const UNIT_ACTOR_SCRIPT := preload("res://scripts/combat/unit_actor.gd")
const CARDINAL_DIRECTIONS := [
	Vector2i.LEFT,
	Vector2i.RIGHT,
	Vector2i.UP,
	Vector2i.DOWN
]

@onready var grid_manager = $GridManager
@onready var movement_system = $MovementSystem
@onready var turn_manager = $TurnManager
@onready var damage_system = $DamageSystem
@onready var status_system = $StatusSystem
@onready var objective_system = $ObjectiveSystem
@onready var enemy_ai = $EnemyAI
@onready var intent_system = $IntentSystem
@onready var unit_layer: Node2D = $UnitLayer
@onready var round_label: Label = $CombatHud/RoundLabel
@onready var phase_label: Label = $CombatHud/PhaseLabel
@onready var end_turn_button: Button = $CombatHud/EndTurnButton
@onready var selected_unit_label: Label = $CombatHud/SelectedUnitLabel
@onready var ability_list: VBoxContainer = $CombatHud/AbilityList

var actors_by_tile: Dictionary = {}
var selected_actor = null
var selected_ability_id := ""
var enemy_intents: Dictionary = {}
var encounter_id := "clear_the_nest"
var party_members: Array = []
var combat_locked := false


func _ready() -> void:
	var encounter := DataRegistry.get_encounter(encounter_id)
	if encounter.is_empty():
		push_error("CombatScene: Encounter '%s' was not found." % encounter_id)
		return

	grid_manager.position = Vector2(156.0, 112.0)
	grid_manager.setup_from_encounter(encounter)
	_spawn_encounter_units(encounter)
	_refresh_tactical_states()
	intent_system.setup(grid_manager)
	movement_system.setup(grid_manager, actors_by_tile, turn_manager)
	_connect_turn_signals()
	objective_system.setup(encounter)
	objective_system.combat_finished.connect(_on_objective_finished)
	turn_manager.start_combat(_get_hero_actors())


func _unhandled_input(event: InputEvent) -> void:
	if combat_locked:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if _try_handle_ability_hotkey(event):
			return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var coordinates: Vector2i = grid_manager.world_to_grid(event.position)
		if selected_actor != null and not selected_ability_id.is_empty():
			if _try_use_selected_ability(coordinates):
				return

		var result: Dictionary = movement_system.try_handle_click(coordinates)
		if result.get("handled", false):
			actors_by_tile = movement_system.actors_by_tile.duplicate()
			selected_actor = movement_system.selected_actor
			_refresh_ability_panel()
			return


func _spawn_encounter_units(encounter: Dictionary) -> void:
	for child in unit_layer.get_children():
		child.queue_free()

	actors_by_tile.clear()
	grid_manager.clear_all_occupants()

	var hero_spawn_points: Array = encounter.get("hero_spawn_points", [])
	var party_to_spawn := party_members if not party_members.is_empty() else PARTY_HERO_IDS
	for i in range(min(party_to_spawn.size(), hero_spawn_points.size())):
		var spawn_point_variant = hero_spawn_points[i]
		if not (spawn_point_variant is Dictionary):
			push_warning("CombatScene: Hero spawn point %d is not a dictionary." % i)
			continue

		var spawn_point: Dictionary = spawn_point_variant
		var coordinates := Vector2i(int(spawn_point.get("x", -1)), int(spawn_point.get("y", -1)))
		var party_member = party_to_spawn[i]
		if party_member is String:
			_spawn_unit(String(party_member), "hero", coordinates)
		elif party_member is Dictionary:
			_spawn_unit_from_data(party_member, "hero", coordinates)

	for enemy_entry_variant in encounter.get("enemies", []):
		if not (enemy_entry_variant is Dictionary):
			push_warning("CombatScene: Enemy entry must be a dictionary.")
			continue

		var enemy_entry: Dictionary = enemy_entry_variant
		var coordinates := Vector2i(int(enemy_entry.get("x", -1)), int(enemy_entry.get("y", -1)))
		_spawn_unit(String(enemy_entry.get("unit_id", "")), "enemy", coordinates)


func _spawn_unit(unit_id: String, team: String, coordinates: Vector2i) -> void:
	if unit_id.is_empty():
		push_warning("CombatScene: Cannot spawn a unit with an empty id.")
		return
	if not grid_manager.is_in_bounds(coordinates):
		push_warning("CombatScene: Cannot spawn '%s' out of bounds at %s." % [unit_id, coordinates])
		return
	if grid_manager.is_occupied(coordinates):
		push_warning("CombatScene: Cannot spawn '%s' on occupied tile %s." % [unit_id, coordinates])
		return

	var unit_data := DataRegistry.get_unit(unit_id)
	if unit_data.is_empty():
		push_warning("CombatScene: No unit data found for '%s'." % unit_id)
		return

	_spawn_unit_from_data(unit_data, team, coordinates)


func _spawn_unit_from_data(unit_data: Dictionary, team: String, coordinates: Vector2i) -> void:
	var actor = UNIT_ACTOR_SCRIPT.new()
	actor.setup(unit_data, team, coordinates)
	actor.position = grid_manager.grid_to_world(coordinates)
	unit_layer.add_child(actor)
	grid_manager.set_occupant(coordinates, actor.get_occupancy_data())
	actors_by_tile[coordinates] = actor


func _get_hero_actors() -> Array:
	var heroes: Array = []
	for actor in actors_by_tile.values():
		if actor != null and actor.team == "hero":
			heroes.append(actor)
	return heroes


func _get_enemy_actors() -> Array:
	var enemies: Array = []
	for actor in actors_by_tile.values():
		if actor != null and actor.team == "enemy":
			enemies.append(actor)
	return enemies


func _find_actor_by_unit_id(unit_id: String):
	for actor in actors_by_tile.values():
		if actor != null and actor.unit_id == unit_id:
			return actor
	return null


func _connect_turn_signals() -> void:
	if not turn_manager.phase_changed.is_connected(_on_phase_changed):
		turn_manager.phase_changed.connect(_on_phase_changed)
	if not turn_manager.round_changed.is_connected(_on_round_changed):
		turn_manager.round_changed.connect(_on_round_changed)
	if not turn_manager.player_phase_started.is_connected(_on_player_phase_started):
		turn_manager.player_phase_started.connect(_on_player_phase_started)
	if not end_turn_button.pressed.is_connected(_on_end_turn_pressed):
		end_turn_button.pressed.connect(_on_end_turn_pressed)


func _on_round_changed(round_number: int) -> void:
	round_label.text = "Round %d" % round_number


func _on_phase_changed(phase_name: String) -> void:
	if combat_locked:
		return
	phase_label.text = phase_name
	end_turn_button.disabled = turn_manager.current_phase != turn_manager.Phase.PLAYER
	if turn_manager.current_phase != turn_manager.Phase.PLAYER:
		movement_system.clear_selection()
		selected_actor = null
		selected_ability_id = ""
	if turn_manager.current_phase == turn_manager.Phase.ENEMY_INTENT:
		_plan_enemy_intents()
		turn_manager.finish_enemy_intent_phase()
	if turn_manager.current_phase == turn_manager.Phase.ENEMY:
		_apply_formation_guard()
		_execute_enemy_intents()
		turn_manager.finish_enemy_phase()
	if turn_manager.current_phase == turn_manager.Phase.HAZARD_STATUS:
		_apply_end_of_round_hazards()
		objective_system.record_round_end(turn_manager.round_number, _get_hero_actors(), Callable(self, "_find_actor_by_unit_id"))
		_check_objectives()
		turn_manager.finish_hazard_status_phase()
	movement_system.sync_actor_state()
	_refresh_grid_occupancy()
	_refresh_tactical_states()
	_refresh_ability_panel()


func _on_player_phase_started() -> void:
	for hero in _get_hero_actors():
		status_system.on_unit_turn_start(hero)
	movement_system.sync_actor_state()
	_refresh_grid_occupancy()
	_refresh_tactical_states()
	_refresh_ability_panel()


func _on_end_turn_pressed() -> void:
	if combat_locked:
		return
	turn_manager.end_player_phase()


func _refresh_grid_occupancy() -> void:
	for tile in actors_by_tile.keys():
		var actor = actors_by_tile[tile]
		if actor == null:
			continue
		grid_manager.set_occupant(tile, actor.get_occupancy_data())


func _plan_enemy_intents() -> void:
	_apply_marrow_knight_intent_passive()
	enemy_intents = enemy_ai.choose_intents(_get_enemy_actors(), _get_hero_actors(), grid_manager, actors_by_tile)
	intent_system.set_intents(enemy_intents)


func _execute_enemy_intents() -> void:
	var intents_snapshot: Array = enemy_intents.values().duplicate(true)
	for intent in intents_snapshot:
		_execute_enemy_intent(intent)
	enemy_intents.clear()
	intent_system.clear_intents()
	_check_objectives()


func _execute_enemy_intent(intent: Dictionary) -> void:
	var enemy = _find_actor_by_unit_id(String(intent.get("unit_id", "")))
	if enemy == null or enemy.is_defeated():
		return

	_trigger_marrow_knight_phase_shift(enemy)

	match String(intent.get("type", "")):
		"crawler":
			var move_destination: Vector2i = _resolve_enemy_move_destination(enemy, intent)
			if _can_actor_move_to_tile(enemy, move_destination):
				_move_actor_to_tile(enemy, move_destination)
			var target_actor = _find_actor_by_unit_id(String(intent.get("target_unit_id", "")))
			if target_actor != null and not target_actor.is_defeated() and _is_adjacent(enemy.grid_position, target_actor.grid_position):
				var pounce_result: Dictionary = damage_system.apply_ability(enemy, target_actor, {"damage_bonus": 0})
				if bool(pounce_result.get("defeated", false)):
					_defeat_unit(target_actor)
		"brute":
			var brute_destination: Vector2i = _resolve_enemy_move_destination(enemy, intent)
			if _can_actor_move_to_tile(enemy, brute_destination):
				_move_actor_to_tile(enemy, brute_destination)
			for tile_variant in intent.get("attack_tiles", []):
				var tile: Vector2i = tile_variant
				var target = actors_by_tile.get(tile, null)
				if target != null and target.team == "hero":
					var smash_result: Dictionary = damage_system.apply_ability(enemy, target, {"damage_bonus": 0})
					if bool(smash_result.get("defeated", false)):
						_defeat_unit(target)
		"spitter":
			var spitter_destination: Vector2i = _resolve_enemy_move_destination(enemy, intent)
			if _can_actor_move_to_tile(enemy, spitter_destination):
				_move_actor_to_tile(enemy, spitter_destination)
			for tile_variant in intent.get("line_tiles", []):
				var tile: Vector2i = tile_variant
				if grid_manager.blocks_line_of_sight(tile):
					var blocked_target = actors_by_tile.get(tile, null)
					if blocked_target != null and blocked_target.team == "hero":
						var blocked_result: Dictionary = damage_system.apply_ability(enemy, blocked_target, {"damage_bonus": 0})
						if bool(blocked_result.get("defeated", false)):
							_defeat_unit(blocked_target)
					break
				var target = actors_by_tile.get(tile, null)
				if target != null:
					if target.team == "hero":
						var spit_result: Dictionary = damage_system.apply_ability(enemy, target, {"damage_bonus": 0})
						if bool(spit_result.get("defeated", false)):
							_defeat_unit(target)
					break
		"marrow_knight":
			_execute_marrow_knight_intent(enemy, intent)

	_refresh_grid_occupancy()
	_refresh_tactical_states()
	movement_system.update_actor_lookup(actors_by_tile)


func _refresh_tactical_states() -> void:
	for actor in actors_by_tile.values():
		if actor == null:
			continue

		var adjacent_allies := _count_adjacent_heroes(actor.grid_position)
		var is_in_formation: bool = actor.team == "hero" and adjacent_allies > 0
		var is_isolated: bool = actor.team == "hero" and adjacent_allies == 0
		var is_flanked: bool = actor.team == "enemy" and adjacent_allies >= 2

		actor.set_tactical_state("in_formation", is_in_formation)
		actor.set_tactical_state("isolated", is_isolated)
		actor.set_tactical_state("flanked", is_flanked)


func _count_adjacent_heroes(origin: Vector2i) -> int:
	var count := 0
	for direction in CARDINAL_DIRECTIONS:
		var tile: Vector2i = origin + direction
		var actor = actors_by_tile.get(tile, null)
		if actor != null and actor.team == "hero" and not actor.is_defeated():
			count += 1
	return count


func _is_adjacent(a: Vector2i, b: Vector2i) -> bool:
	return absi(a.x - b.x) + absi(a.y - b.y) == 1


func _apply_formation_guard() -> void:
	_refresh_tactical_states()
	for hero in _get_hero_actors():
		if hero.has_tactical_state("in_formation"):
			status_system.add_guard(hero, 1)


func _refresh_ability_panel() -> void:
	for child in ability_list.get_children():
		child.queue_free()

	if selected_actor == null:
		selected_unit_label.text = "Selected: None"
		movement_system.clear_targetable_tiles()
		return

	selected_unit_label.text = "Selected: %s" % selected_actor.unit_name
	if selected_actor.action_used or turn_manager.current_phase != turn_manager.Phase.PLAYER:
		movement_system.clear_targetable_tiles()
		return

	for index in range(selected_actor.abilities.size()):
		var ability_id_variant = selected_actor.abilities[index]
		var ability_id := String(ability_id_variant)
		var ability_data := DataRegistry.get_ability(ability_id)
		if ability_data.is_empty():
			continue

		var button := Button.new()
		button.text = "%d. %s" % [index + 1, String(ability_data.get("name", ability_id))]
		button.toggle_mode = true
		button.button_pressed = selected_ability_id == ability_id
		button.pressed.connect(_on_ability_pressed.bind(ability_id))
		ability_list.add_child(button)

	_refresh_targeting_preview()


func _on_ability_pressed(ability_id: String) -> void:
	if selected_ability_id == ability_id:
		selected_ability_id = ""
	else:
		selected_ability_id = ability_id
	_refresh_ability_panel()


func _try_use_selected_ability(coordinates: Vector2i) -> bool:
	if not grid_manager.is_in_bounds(coordinates):
		return false
	if selected_actor == null or selected_actor.action_used:
		return false

	var ability_data := DataRegistry.get_ability(selected_ability_id)
	if ability_data.is_empty():
		return false
	if not _is_valid_ability_target(selected_actor, coordinates, ability_data):
		return false

	var target_actor = actors_by_tile.get(coordinates, null)
	var target_mode := String(ability_data.get("target", "enemy"))

	match target_mode:
		"self":
			if selected_ability_id == "vanguard_shield_wall":
				status_system.add_guard(selected_actor, int(ability_data.get("guard_stacks", 1)))
		"enemy":
			if target_actor == null:
				return false
			if ability_data.has("apply_status"):
				if String(ability_data.get("apply_status", "")) == "marked":
					status_system.add_marked(target_actor, int(ability_data.get("status_stacks", 1)))
			else:
				var bonus_damage := _get_attack_bonus(selected_actor, target_actor, selected_ability_id, ability_data)
				var damage_result: Dictionary = damage_system.apply_ability(selected_actor, target_actor, ability_data, bonus_damage)
				if bool(damage_result.get("defeated", false)):
					_defeat_unit(target_actor)
				elif ability_data.has("forced_movement"):
					_apply_forced_movement(selected_actor, target_actor, String(ability_data.get("forced_movement", "")))

	selected_actor.action_used = true
	selected_ability_id = ""
	_refresh_grid_occupancy()
	_refresh_tactical_states()
	movement_system.update_actor_lookup(actors_by_tile)
	movement_system.sync_actor_state()
	_refresh_ability_panel()
	_check_objectives()
	return true


func _try_handle_ability_hotkey(event: InputEventKey) -> bool:
	if selected_actor == null or turn_manager.current_phase != turn_manager.Phase.PLAYER or selected_actor.action_used:
		return false

	var number_pressed := -1
	match event.keycode:
		KEY_1:
			number_pressed = 0
		KEY_2:
			number_pressed = 1
		KEY_3:
			number_pressed = 2
		KEY_4:
			number_pressed = 3
		KEY_5:
			number_pressed = 4
		KEY_6:
			number_pressed = 5
		KEY_7:
			number_pressed = 6
		KEY_8:
			number_pressed = 7
		KEY_9:
			number_pressed = 8
		_:
			return false

	if number_pressed < 0 or number_pressed >= selected_actor.abilities.size():
		return false

	_on_ability_pressed(String(selected_actor.abilities[number_pressed]))
	return true


func _get_attack_bonus(attacker, target, ability_id: String, ability_data: Dictionary) -> int:
	var bonus_damage := 0
	if target != null and target.has_tactical_state("flanked"):
		bonus_damage += 1
		bonus_damage += int(ability_data.get("flanked_bonus_damage", 0))
	return bonus_damage


func _refresh_targeting_preview() -> void:
	if selected_actor == null or selected_ability_id.is_empty():
		movement_system.clear_targetable_tiles()
		return

	var ability_data := DataRegistry.get_ability(selected_ability_id)
	if ability_data.is_empty():
		movement_system.clear_targetable_tiles()
		return

	var preview_tiles: Array = []
	for actor in actors_by_tile.values():
		if actor == null:
			continue
		if _is_valid_ability_target(selected_actor, actor.grid_position, ability_data):
			preview_tiles.append(actor.grid_position)

	if String(ability_data.get("target", "")) == "self":
		preview_tiles.append(selected_actor.grid_position)

	movement_system.set_targetable_tiles(preview_tiles)


func _apply_forced_movement(source_actor, target_actor, movement_kind: String) -> void:
	if source_actor == null or target_actor == null or target_actor.is_defeated():
		return

	var direction := _get_forced_movement_direction(source_actor.grid_position, target_actor.grid_position, movement_kind)
	if direction == Vector2i.ZERO:
		return

	var destination: Vector2i = target_actor.grid_position + direction
	if not grid_manager.is_in_bounds(destination):
		if movement_kind == "push":
			_apply_collision_damage(target_actor)
		return

	var tile_data: Dictionary = grid_manager.get_tile_data(destination)
	var blocked: bool = not bool(tile_data.get("walkable", true)) or grid_manager.is_occupied(destination)
	if blocked:
		if movement_kind == "push":
			_apply_collision_damage(target_actor)
		return

	_move_actor_to_tile(target_actor, destination)
	_apply_fire_entry_damage(target_actor)


func _get_forced_movement_direction(source_tile: Vector2i, target_tile: Vector2i, movement_kind: String) -> Vector2i:
	var delta: Vector2i = target_tile - source_tile
	var direction := Vector2i.ZERO

	if abs(delta.x) > abs(delta.y):
		direction = Vector2i(signi(delta.x), 0)
	elif abs(delta.y) > 0:
		direction = Vector2i(0, signi(delta.y))

	if movement_kind == "pull":
		direction *= -1

	return direction


func _move_actor_to_tile(actor, destination: Vector2i) -> void:
	var previous_tile: Vector2i = actor.grid_position
	grid_manager.clear_occupant(previous_tile)
	actors_by_tile.erase(previous_tile)
	actor.move_to_grid(grid_manager.grid_to_world(destination), destination)
	grid_manager.set_occupant(destination, actor.get_occupancy_data())
	actors_by_tile[destination] = actor
	_refresh_grid_occupancy()
	_refresh_tactical_states()
	movement_system.update_actor_lookup(actors_by_tile)


func _apply_collision_damage(actor) -> void:
	var damage_result: Dictionary = damage_system.apply_flat_damage(actor, 1)
	if bool(damage_result.get("defeated", false)):
		_defeat_unit(actor)
	else:
		_refresh_grid_occupancy()


func _apply_fire_entry_damage(actor) -> void:
	if actor == null or actor.is_defeated():
		return
	var tile_data: Dictionary = grid_manager.get_tile_data(actor.grid_position)
	if String(tile_data.get("terrain_id", "")) != "fire":
		return

	var damage_result: Dictionary = damage_system.apply_flat_damage(actor, 1)
	if bool(damage_result.get("defeated", false)):
		_defeat_unit(actor)
	else:
		_refresh_grid_occupancy()


func _apply_end_of_round_hazards() -> void:
	var actors_snapshot: Array = actors_by_tile.values().duplicate()
	for actor in actors_snapshot:
		if actor == null or actor.is_defeated():
			continue
		var tile_data: Dictionary = grid_manager.get_tile_data(actor.grid_position)
		if String(tile_data.get("terrain_id", "")) == "fire":
			var damage_result: Dictionary = damage_system.apply_flat_damage(actor, 1)
			if bool(damage_result.get("defeated", false)):
				_defeat_unit(actor)
	for hero in _get_hero_actors():
		if hero == null or hero.is_defeated() or not hero.has_tactical_state("isolated"):
			continue
		if status_system.consume_guard(hero, 1) <= 0:
			var isolated_result: Dictionary = damage_system.apply_flat_damage(hero, 1)
			if bool(isolated_result.get("defeated", false)):
				_defeat_unit(hero)
	_refresh_grid_occupancy()
	_refresh_tactical_states()


func _is_valid_ability_target(actor, coordinates: Vector2i, ability_data: Dictionary) -> bool:
	var target_mode := String(ability_data.get("target", "enemy"))
	var target_actor = actors_by_tile.get(coordinates, null)
	var distance := absi(coordinates.x - actor.grid_position.x) + absi(coordinates.y - actor.grid_position.y)
	var ability_range: int = actor.get_stat("range")

	match target_mode:
		"self":
			return coordinates == actor.grid_position
		"enemy":
			return target_actor != null and target_actor.team == "enemy" and distance <= ability_range
		_:
			return false


func _defeat_unit(actor) -> void:
	if actor == null:
		return

	var tile_to_remove: Variant = null
	for tile in actors_by_tile.keys():
		if actors_by_tile[tile] == actor:
			tile_to_remove = tile
			break

	if tile_to_remove != null:
		actors_by_tile.erase(tile_to_remove)
		grid_manager.clear_occupant(tile_to_remove)

	if selected_actor == actor:
		selected_actor = null
		selected_ability_id = ""
		movement_system.clear_selection()

	actor.queue_free()
	movement_system.update_actor_lookup(actors_by_tile)
	_refresh_tactical_states()
	_refresh_ability_panel()
	_check_objectives()


func _check_objectives() -> void:
	objective_system.check_resolution(
		turn_manager.round_number,
		_get_hero_actors(),
		_get_enemy_actors(),
		Callable(self, "_find_actor_by_unit_id")
	)


func _on_objective_finished(victory: bool, result: Dictionary) -> void:
	if combat_locked:
		return
	combat_locked = true
	end_turn_button.disabled = true
	intent_system.clear_intents()
	combat_finished.emit(victory, result)


func _execute_marrow_knight_intent(enemy, intent: Dictionary) -> void:
	var ability_id := String(intent.get("ability_id", ""))
	enemy.set_runtime_flag("last_intent_ability", ability_id)
	if ability_id == "marrow_raise_bone_wall":
		var summon_tiles: Array = intent.get("summon_tiles", [])
		_summon_bone_walls(summon_tiles)
		enemy.set_runtime_flag(
			"intent_cycle_index",
			int(enemy.get_runtime_flag("intent_cycle_index", 0)) + 1
		)
		return

	if ability_id == "marrow_punish_the_lone":
		var move_destination: Vector2i = _resolve_enemy_move_destination(enemy, intent)
		if _can_actor_move_to_tile(enemy, move_destination):
			_move_actor_to_tile(enemy, move_destination)
		var punish_target = _find_actor_by_unit_id(String(intent.get("target_unit_id", "")))
		if punish_target != null and not punish_target.is_defeated() and _is_adjacent(enemy.grid_position, punish_target.grid_position):
			var punish_ability := DataRegistry.get_ability("marrow_punish_the_lone")
			var punish_result: Dictionary = damage_system.apply_ability(enemy, punish_target, punish_ability)
			if bool(punish_result.get("defeated", false)):
				_defeat_unit(punish_target)
		return

	var bone_cleave := DataRegistry.get_ability("marrow_bone_cleave")
	for tile_variant in intent.get("attack_tiles", []):
		var target = actors_by_tile.get(tile_variant, null)
		if target != null and target.team == "hero":
			var cleave_result: Dictionary = damage_system.apply_ability(enemy, target, bone_cleave)
			if bool(cleave_result.get("defeated", false)):
				_defeat_unit(target)
	enemy.set_runtime_flag(
		"intent_cycle_index",
		int(enemy.get_runtime_flag("intent_cycle_index", 0)) + 1
	)


func _apply_marrow_knight_intent_passive() -> void:
	var isolated_heroes: Array = []
	for hero in _get_hero_actors():
		if hero == null or hero.is_defeated():
			continue
		if hero.has_tactical_state("isolated"):
			isolated_heroes.append(hero)

	if isolated_heroes.is_empty():
		return

	var target = isolated_heroes[0]
	for hero in isolated_heroes:
		if hero.current_hp < target.current_hp:
			target = hero
	status_system.add_marked(target, 1)


func _trigger_marrow_knight_phase_shift(enemy) -> void:
	if enemy == null or enemy.unit_id != "boss_marrow_knight":
		return
	if bool(enemy.get_runtime_flag("phase_shifted", false)):
		return
	if enemy.current_hp > int(ceil(float(enemy.get_stat("hp")) * 0.5)):
		return

	enemy.set_runtime_flag("phase_shifted", true)
	var summon_tiles := _get_bone_wall_spawn_tiles(enemy.grid_position)
	_summon_bone_walls(summon_tiles)


func _get_bone_wall_spawn_tiles(origin: Vector2i) -> Array:
	var summon_tiles: Array = []
	for direction in CARDINAL_DIRECTIONS:
		var tile: Vector2i = origin + direction
		if summon_tiles.size() >= 2:
			break
		if not grid_manager.is_in_bounds(tile):
			continue
		if grid_manager.is_occupied(tile):
			continue
		if grid_manager.get_movement_cost(tile) < 0:
			continue
		summon_tiles.append(tile)
	return summon_tiles


func _summon_bone_walls(tiles: Array) -> void:
	for tile_variant in tiles:
		var tile: Vector2i = tile_variant
		if not grid_manager.is_in_bounds(tile):
			continue
		if grid_manager.is_occupied(tile):
			continue
		grid_manager.set_tile_terrain(tile, "bone_wall")


func _can_actor_move_to_tile(actor, destination: Vector2i) -> bool:
	if actor == null:
		return false
	if destination == actor.grid_position:
		return false
	if not grid_manager.is_in_bounds(destination):
		return false
	if grid_manager.is_occupied(destination):
		return false
	return grid_manager.get_movement_cost(destination) >= 0


func _resolve_enemy_move_destination(enemy, intent: Dictionary) -> Vector2i:
	if enemy == null:
		return Vector2i.ZERO

	var planned_destination: Vector2i = intent.get("move_destination", enemy.grid_position)
	if _can_actor_move_to_tile(enemy, planned_destination):
		return planned_destination
	if _should_enemy_hold_position(enemy, intent):
		return enemy.grid_position

	var hero_actors: Array = _get_hero_actors()
	var best_destination: Vector2i = enemy.grid_position
	var best_distance: int = 999999
	var reachable_tiles: Array = enemy_ai.get_reachable_move_tiles(enemy.grid_position, enemy.get_stat("move"), grid_manager, actors_by_tile)

	for tile_variant in reachable_tiles:
		var candidate_tile: Vector2i = tile_variant
		if not _can_actor_move_to_tile(enemy, candidate_tile):
			continue

		var distance: int = enemy_ai.distance_to_nearest_hero(candidate_tile, hero_actors)
		if distance < best_distance:
			best_distance = distance
			best_destination = candidate_tile

	return best_destination


func _should_enemy_hold_position(enemy, intent: Dictionary) -> bool:
	match String(intent.get("type", "")):
		"crawler":
			var target_actor = _find_actor_by_unit_id(String(intent.get("target_unit_id", "")))
			return target_actor != null and not target_actor.is_defeated() and _is_adjacent(enemy.grid_position, target_actor.grid_position)
		"brute":
			for tile_variant in intent.get("attack_tiles", []):
				var tile: Vector2i = tile_variant
				var target = actors_by_tile.get(tile, null)
				if target != null and target.team == "hero":
					return true
			return false
		"spitter":
			for tile_variant in intent.get("line_tiles", []):
				var tile: Vector2i = tile_variant
				if grid_manager.blocks_line_of_sight(tile):
					var blocked_target = actors_by_tile.get(tile, null)
					return blocked_target != null and blocked_target.team == "hero"
				var target = actors_by_tile.get(tile, null)
				if target != null:
					return target.team == "hero"
			return false
		"marrow_knight":
			if String(intent.get("ability_id", "")) != "marrow_punish_the_lone":
				return true
			var punish_target = _find_actor_by_unit_id(String(intent.get("target_unit_id", "")))
			return punish_target != null and not punish_target.is_defeated() and _is_adjacent(enemy.grid_position, punish_target.grid_position)
		_:
			return false
