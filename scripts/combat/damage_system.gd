extends Node

@export var status_system_path: NodePath

@onready var status_system = get_node(status_system_path)


func apply_ability(attacker, target, ability_data: Dictionary, bonus_damage: int = 0) -> Dictionary:
	var base_damage: int = attacker.get_stat("power")
	var bonuses: int = int(ability_data.get("damage_bonus", 0)) + bonus_damage
	bonuses += status_system.consume_marked_bonus(target)
	var armor: int = target.get_stat("armor")

	var pre_guard_damage: int = max(base_damage + bonuses - armor, 1)
	var guard_result: Dictionary = status_system.apply_guard_reduction(target, pre_guard_damage)
	var final_damage: int = max(int(guard_result.get("damage", pre_guard_damage)), 1)
	target.apply_damage(final_damage)

	return {
		"final_damage": final_damage,
		"base_damage": base_damage,
		"bonuses": bonuses,
		"armor": armor,
		"guard_consumed": int(guard_result.get("guard_consumed", 0)),
		"defeated": target.is_defeated()
	}


func apply_flat_damage(target, amount: int) -> Dictionary:
	var final_damage: int = max(amount, 1)
	target.apply_damage(final_damage)
	return {
		"final_damage": final_damage,
		"defeated": target.is_defeated()
	}
