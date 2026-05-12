extends Node

signal phase_changed(phase_name: String)
signal round_changed(round_number: int)
signal player_phase_started()

enum Phase {
	ENEMY_INTENT,
	PLAYER,
	ENEMY,
	HAZARD_STATUS
}

var round_number := 1
var current_phase: Phase = Phase.ENEMY_INTENT
var hero_actors: Array = []


func start_combat(heroes: Array) -> void:
	hero_actors = heroes.duplicate()
	round_number = 1
	_begin_enemy_intent_phase()


func end_player_phase() -> void:
	if current_phase != Phase.PLAYER:
		return

	current_phase = Phase.ENEMY
	_emit_state()
 

func finish_enemy_intent_phase() -> void:
	if current_phase != Phase.ENEMY_INTENT:
		return
	_begin_player_phase()


func finish_enemy_phase() -> void:
	if current_phase != Phase.ENEMY:
		return
	current_phase = Phase.HAZARD_STATUS
	_emit_state()


func finish_hazard_status_phase() -> void:
	if current_phase != Phase.HAZARD_STATUS:
		return
	_begin_next_round()


func can_player_control_unit(actor) -> bool:
	return actor != null and current_phase == Phase.PLAYER and actor.team == "hero"


func get_phase_name() -> String:
	match current_phase:
		Phase.ENEMY_INTENT:
			return "Enemy Intent Phase"
		Phase.PLAYER:
			return "Player Phase"
		Phase.ENEMY:
			return "Enemy Phase"
		Phase.HAZARD_STATUS:
			return "Hazard/Status Phase"
		_:
			return "Unknown Phase"


func _begin_player_phase() -> void:
	current_phase = Phase.PLAYER
	_refresh_hero_phase_resources()
	_emit_state()
	player_phase_started.emit()


func _begin_enemy_intent_phase() -> void:
	current_phase = Phase.ENEMY_INTENT
	_emit_state()


func _begin_next_round() -> void:
	round_number += 1
	_begin_enemy_intent_phase()


func _refresh_hero_phase_resources() -> void:
	for hero in hero_actors:
		if hero == null:
			continue
		hero.refresh_turn_resources()


func _emit_state() -> void:
	round_changed.emit(round_number)
	phase_changed.emit(get_phase_name())
