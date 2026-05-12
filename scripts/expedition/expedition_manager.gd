extends Control

const COMBAT_SCENE := preload("res://scenes/combat/combat_scene.tscn")
const REWARD_SCREEN_SCENE := preload("res://scenes/expedition/reward_screen.tscn")

@onready var node_label: Label = $Hud/NodeLabel
@onready var status_label: Label = $Hud/StatusLabel
@onready var retreat_button: Button = $Hud/RetreatButton
@onready var next_nodes_list: VBoxContainer = $Hud/NextNodesList
@onready var overlay_label: Label = $Hud/OverlayLabel
@onready var combat_host: Node = $CombatHost

var expedition: Dictionary = {}
var current_node_id := ""
var party_members: Array = []
var active_combat = null
var active_reward_screen = null
var expedition_locked := false


func _ready() -> void:
	_build_party()
	expedition = DataRegistry.get_expedition("expedition_one_descent")
	if expedition.is_empty():
		push_error("ExpeditionManager: Expedition 'expedition_one_descent' was not found.")
		return
	current_node_id = String(expedition.get("start_node_id", ""))
	retreat_button.pressed.connect(_on_retreat_pressed)
	_show_current_node()


func _build_party() -> void:
	party_members = []
	for hero_id in ["hero_vanguard", "hero_skirmisher", "hero_hexer"]:
		var hero_data := DataRegistry.get_unit(hero_id).duplicate(true)
		hero_data["relics"] = []
		party_members.append(hero_data)


func _show_current_node() -> void:
	if expedition_locked:
		return

	var node := _get_current_node()
	if node.is_empty():
		push_error("ExpeditionManager: Node '%s' was not found." % current_node_id)
		return

	node_label.text = "Current Node: %s" % String(node.get("name", current_node_id))
	_clear_next_nodes()
	overlay_label.visible = false
	_update_retreat_state()

	match String(node.get("type", "")):
		"combat":
			status_label.text = "Combat"
			_start_combat(String(node.get("encounter_id", "")))
		"relic_cache":
			status_label.text = "Relic Cache"
			_show_reward_screen(Array(node.get("reward_relic_ids", [])), true)


func _start_combat(encounter_id: String) -> void:
	if expedition_locked:
		return
	if active_combat != null:
		active_combat.queue_free()

	active_combat = COMBAT_SCENE.instantiate()
	active_combat.encounter_id = encounter_id
	active_combat.party_members = party_members
	active_combat.combat_finished.connect(_on_combat_finished)
	combat_host.add_child(active_combat)
	_update_retreat_state()


func _on_combat_finished(victory: bool, _result: Dictionary) -> void:
	if active_combat != null:
		active_combat.queue_free()
		active_combat = null
	_update_retreat_state()

	if not victory:
		_finish_expedition("Defeat", "Expedition Failed")
		return

	var node := _get_current_node()
	if String(node.get("encounter_id", "")) == "marrow_knight":
		_finish_expedition("Prototype Complete", "Boss Defeated")
		return

	if node.has("reward_relic_ids") and not Array(node.get("reward_relic_ids", [])).is_empty():
		_show_overlay("Victory")
		_show_reward_screen(Array(node.get("reward_relic_ids", [])), false)
	else:
		_populate_next_nodes()


func _show_reward_screen(relic_ids: Array, _auto_advance: bool) -> void:
	if active_reward_screen != null:
		active_reward_screen.queue_free()
	var reward_screen = REWARD_SCREEN_SCENE.instantiate()
	active_reward_screen = reward_screen
	add_child(reward_screen)
	reward_screen.setup(relic_ids, party_members)
	_update_retreat_state()
	reward_screen.reward_confirmed.connect(func(relic_id: String, hero_id: String) -> void:
		_apply_relic_to_hero(relic_id, hero_id)
		active_reward_screen = null
		reward_screen.queue_free()
		_populate_next_nodes()
	)


func _apply_relic_to_hero(relic_id: String, hero_id: String) -> void:
	var relic_data: Dictionary = DataRegistry.relics.get(relic_id, {})
	for hero in party_members:
		if String(hero.get("id", "")) != hero_id:
			continue
		var relics: Array = hero.get("relics", [])
		relics.append(relic_id)
		hero["relics"] = relics
		var stats: Dictionary = hero.get("stats", {})
		for stat_name in Dictionary(relic_data.get("stat_bonuses", {})).keys():
			stats[stat_name] = int(stats.get(stat_name, 0)) + int(relic_data["stat_bonuses"][stat_name])
		hero["stats"] = stats
		break


func _populate_next_nodes() -> void:
	if expedition_locked:
		return
	status_label.text = "Choose Next Node"
	_clear_next_nodes()
	_update_retreat_state()
	var node := _get_current_node()
	for next_node_id_variant in node.get("next_node_ids", []):
		var next_node_id := String(next_node_id_variant)
		var next_node := _find_node(next_node_id)
		var button := Button.new()
		button.text = String(next_node.get("name", next_node_id))
		button.pressed.connect(_on_next_node_pressed.bind(next_node_id))
		next_nodes_list.add_child(button)


func _on_next_node_pressed(next_node_id: String) -> void:
	if expedition_locked:
		return
	current_node_id = next_node_id
	_show_current_node()


func _on_retreat_pressed() -> void:
	if active_combat != null or active_reward_screen != null or expedition_locked:
		return
	_finish_expedition("Retreated", "Expedition Ended")


func _show_overlay(text_value: String) -> void:
	overlay_label.text = text_value
	overlay_label.visible = true


func _clear_next_nodes() -> void:
	for child in next_nodes_list.get_children():
		child.queue_free()


func _finish_expedition(overlay_text: String, status_text: String) -> void:
	expedition_locked = true
	_clear_next_nodes()
	status_label.text = status_text
	_show_overlay(overlay_text)
	_update_retreat_state()


func _update_retreat_state() -> void:
	retreat_button.disabled = expedition_locked or active_combat != null or active_reward_screen != null


func _get_current_node() -> Dictionary:
	return _find_node(current_node_id)


func _find_node(node_id: String) -> Dictionary:
	for node_variant in expedition.get("nodes", []):
		if node_variant is Dictionary and String(node_variant.get("id", "")) == node_id:
			return node_variant
	return {}
