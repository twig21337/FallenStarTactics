extends Control

signal reward_confirmed(relic_id: String, hero_id: String)

@onready var relic_list: VBoxContainer = $Panel/RelicList
@onready var hero_list: VBoxContainer = $Panel/HeroList
@onready var confirm_button: Button = $Panel/ConfirmButton

var selected_relic_id := ""
var selected_hero_id := ""


func setup(relic_ids: Array, party_members: Array) -> void:
	selected_relic_id = ""
	selected_hero_id = ""

	for child in relic_list.get_children():
		child.queue_free()
	for child in hero_list.get_children():
		child.queue_free()

	for relic_id_variant in relic_ids:
		var relic_id := String(relic_id_variant)
		var relic_data: Dictionary = DataRegistry.relics.get(relic_id, {})
		var button := Button.new()
		button.text = String(relic_data.get("name", relic_id))
		button.toggle_mode = true
		button.set_meta("entry_id", relic_id)
		button.pressed.connect(_on_relic_pressed.bind(relic_id))
		relic_list.add_child(button)

	for party_member in party_members:
		var hero_id := String(party_member.get("id", ""))
		var button := Button.new()
		button.text = String(party_member.get("name", hero_id))
		button.toggle_mode = true
		button.set_meta("entry_id", hero_id)
		button.pressed.connect(_on_hero_pressed.bind(hero_id))
		hero_list.add_child(button)

	_update_confirm_state()


func _on_relic_pressed(relic_id: String) -> void:
	selected_relic_id = relic_id
	_update_toggle_group(relic_list, relic_id)
	_update_confirm_state()


func _on_hero_pressed(hero_id: String) -> void:
	selected_hero_id = hero_id
	_update_toggle_group(hero_list, hero_id)
	_update_confirm_state()


func _update_toggle_group(container: VBoxContainer, selected_id: String) -> void:
	for child in container.get_children():
		if child is Button:
			var button: Button = child
			button.button_pressed = String(button.get_meta("entry_id", "")) == selected_id


func _update_confirm_state() -> void:
	confirm_button.disabled = selected_relic_id.is_empty() or selected_hero_id.is_empty()


func _on_confirm_button_pressed() -> void:
	if confirm_button.disabled:
		return
	reward_confirmed.emit(selected_relic_id, selected_hero_id)
