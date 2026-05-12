extends Node2D

const HERO_COLOR := Color(0.34, 0.85, 0.95, 1.0)
const ENEMY_COLOR := Color(0.95, 0.4, 0.42, 1.0)
const BODY_OUTLINE_COLOR := Color(0.08, 0.08, 0.1, 1.0)
const BODY_SIZE := Vector2(36.0, 36.0)

var unit_id := ""
var team := ""
var unit_name := ""
var stats: Dictionary = {}
var abilities: Array = []
var current_hp := 0
var grid_position: Vector2i = Vector2i.ZERO
var move_used := false
var action_used := false
var defeated := false
var status_stacks: Dictionary = {}
var tactical_states: Dictionary = {}
var runtime_flags: Dictionary = {}

var _name_label: Label
var _hp_label: Label
var _status_label: Label


func _ready() -> void:
	_name_label = Label.new()
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.position = Vector2(-44.0, -54.0)
	_name_label.size = Vector2(88.0, 18.0)
	add_child(_name_label)

	_hp_label = Label.new()
	_hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hp_label.position = Vector2(-44.0, -36.0)
	_hp_label.size = Vector2(88.0, 18.0)
	add_child(_hp_label)

	_status_label = Label.new()
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.position = Vector2(-52.0, -18.0)
	_status_label.size = Vector2(104.0, 18.0)
	add_child(_status_label)

	_refresh_labels()


func setup(actor_data: Dictionary, team_name: String, coordinates: Vector2i) -> void:
	unit_id = String(actor_data.get("id", ""))
	team = team_name
	unit_name = String(actor_data.get("name", "Unknown"))
	stats = Dictionary(actor_data.get("stats", {})).duplicate(true)
	abilities = Array(actor_data.get("abilities", [])).duplicate(true)
	current_hp = int(stats.get("hp", 0))
	grid_position = coordinates
	_refresh_labels()
	queue_redraw()


func get_stat(stat_name: String) -> int:
	return int(stats.get(stat_name, 0))


func get_occupancy_data() -> Dictionary:
	return {
		"unit_id": unit_id,
		"name": unit_name,
		"team": team,
		"grid_position": grid_position,
		"hp": current_hp,
		"move": get_stat("move"),
		"armor": get_stat("armor"),
		"power": get_stat("power"),
		"range": get_stat("range"),
		"move_used": move_used,
		"action_used": action_used,
		"defeated": defeated
	}


func move_to_grid(world_position: Vector2, coordinates: Vector2i) -> void:
	position = world_position
	grid_position = coordinates


func refresh_turn_resources() -> void:
	move_used = false
	action_used = false
	_refresh_labels()


func apply_damage(amount: int) -> void:
	current_hp = max(current_hp - amount, 0)
	if current_hp <= 0:
		defeated = true
	_refresh_labels()


func add_status(status_id: String, stacks: int) -> void:
	status_stacks[status_id] = get_status_stacks(status_id) + stacks
	_refresh_labels()


func remove_status(status_id: String) -> void:
	status_stacks.erase(status_id)
	_refresh_labels()


func get_status_stacks(status_id: String) -> int:
	return int(status_stacks.get(status_id, 0))


func consume_status(status_id: String, stacks: int) -> int:
	var current_stacks: int = get_status_stacks(status_id)
	var consumed: int = min(current_stacks, stacks)
	if consumed <= 0:
		return 0

	var remaining: int = current_stacks - consumed
	if remaining > 0:
		status_stacks[status_id] = remaining
	else:
		status_stacks.erase(status_id)
	_refresh_labels()
	return consumed


func is_defeated() -> bool:
	return defeated


func set_tactical_state(state_id: String, enabled: bool) -> void:
	tactical_states[state_id] = enabled
	_refresh_labels()


func has_tactical_state(state_id: String) -> bool:
	return bool(tactical_states.get(state_id, false))


func set_runtime_flag(flag_id: String, value) -> void:
	runtime_flags[flag_id] = value


func get_runtime_flag(flag_id: String, default_value = null):
	return runtime_flags.get(flag_id, default_value)


func _draw() -> void:
	var body_rect := Rect2(-BODY_SIZE * 0.5, BODY_SIZE)
	draw_rect(body_rect, _get_team_color(), true)
	draw_rect(body_rect, BODY_OUTLINE_COLOR, false, 2.0)


func _refresh_labels() -> void:
	if _name_label != null:
		_name_label.text = unit_name
	if _hp_label != null:
		_hp_label.text = "HP %d" % current_hp
	if _status_label != null:
		var parts: Array[String] = []
		if get_status_stacks("guard") > 0:
			parts.append("Guard %d" % get_status_stacks("guard"))
		if get_status_stacks("marked") > 0:
			parts.append("Marked")
		if has_tactical_state("in_formation"):
			parts.append("Formation")
		if has_tactical_state("isolated"):
			parts.append("Isolated")
		if has_tactical_state("flanked"):
			parts.append("Flanked")
		_status_label.text = ", ".join(parts)


func _get_team_color() -> Color:
	if team == "hero":
		return HERO_COLOR
	return ENEMY_COLOR
