extends Node


func on_unit_turn_start(actor) -> void:
	if actor == null:
		return
	actor.remove_status("guard")


func add_guard(actor, stacks: int) -> void:
	if actor == null or stacks <= 0:
		return
	actor.add_status("guard", stacks)


func add_marked(actor, stacks: int) -> void:
	if actor == null or stacks <= 0:
		return
	actor.add_status("marked", stacks)


func consume_guard(actor, stacks: int) -> int:
	if actor == null or stacks <= 0:
		return 0
	return actor.consume_status("guard", stacks)


func consume_marked_bonus(actor) -> int:
	if actor == null:
		return 0
	if actor.get_status_stacks("marked") <= 0:
		return 0

	actor.remove_status("marked")
	return 1


func apply_guard_reduction(actor, incoming_damage: int) -> Dictionary:
	if actor == null:
		return {
			"damage": incoming_damage,
			"guard_consumed": 0
		}

	var guard_stacks: int = actor.get_status_stacks("guard")
	if guard_stacks <= 0:
		return {
			"damage": incoming_damage,
			"guard_consumed": 0
		}

	var reducible: int = max(incoming_damage - 1, 0)
	var reduction: int = min(guard_stacks, reducible)
	if reduction > 0:
		actor.consume_status("guard", reduction)

	return {
		"damage": incoming_damage - reduction,
		"guard_consumed": reduction
	}
