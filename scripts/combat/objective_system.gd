extends Node

signal combat_finished(victory: bool, result: Dictionary)

var encounter: Dictionary = {}
var bonus_results: Dictionary = {}
var resolved := false


func setup(encounter_data: Dictionary) -> void:
	encounter = encounter_data
	bonus_results.clear()
	resolved = false
	for bonus in encounter.get("bonus_conditions", []):
		if bonus is Dictionary:
			bonus_results[String(bonus.get("type", ""))] = true


func check_resolution(round_number: int, heroes: Array, enemies: Array, find_actor_by_unit_id_fn: Callable) -> void:
	if resolved:
		return
	if heroes.is_empty():
		_resolve(false, {"reason": "all_heroes_defeated"})
		return

	var objective: Dictionary = encounter.get("objective", {})
	match String(objective.get("type", "")):
		"defeat_all_enemies":
			if enemies.is_empty():
				_resolve(true, {"objective_type": "defeat_all_enemies"})
		"destroy_object", "defeat_boss":
			var target_id := String(objective.get("target_unit_id", ""))
			if target_id.is_empty() or find_actor_by_unit_id_fn.call(target_id) == null:
				_resolve(true, {"objective_type": String(objective.get("type", "")), "target_unit_id": target_id})
		"survive_rounds":
			var target_rounds := int(objective.get("rounds", 0))
			if round_number > target_rounds:
				_resolve(true, {"objective_type": "survive_rounds", "rounds": target_rounds})


func record_round_end(round_number: int, heroes: Array, find_actor_by_unit_id_fn: Callable) -> void:
	if resolved:
		return
	for bonus in encounter.get("bonus_conditions", []):
		if not (bonus is Dictionary):
			continue

		match String(bonus.get("type", "")):
			"destroy_before_round":
				var target_id := String(encounter.get("objective", {}).get("target_unit_id", ""))
				var required_round := int(bonus.get("round", 0))
				if round_number >= required_round and find_actor_by_unit_id_fn.call(target_id) != null:
					bonus_results["destroy_before_round"] = false
			"no_hero_isolated_at_round_end":
				for hero in heroes:
					if hero.has_tactical_state("isolated"):
						bonus_results["no_hero_isolated_at_round_end"] = false


func _resolve(victory: bool, result: Dictionary) -> void:
	resolved = true
	var payload := result.duplicate(true)
	payload["bonus_results"] = bonus_results.duplicate(true)
	combat_finished.emit(victory, payload)
