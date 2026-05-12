extends Node

const DATA_ROOT := "res://data/"

const DATASETS := {
	"prototype_rules": {
		"path": DATA_ROOT + "prototype_rules.json",
		"root_key": "",
		"required_fields": [],
		"index_key": ""
	},
	"heroes": {
		"path": DATA_ROOT + "heroes.json",
		"root_key": "heroes",
		"required_fields": ["id", "name", "stats", "abilities"],
		"index_key": "id"
	},
	"enemies": {
		"path": DATA_ROOT + "enemies.json",
		"root_key": "enemies",
		"required_fields": ["id", "name", "stats", "abilities"],
		"index_key": "id"
	},
	"bosses": {
		"path": DATA_ROOT + "bosses.json",
		"root_key": "bosses",
		"required_fields": ["id", "name", "stats", "abilities"],
		"index_key": "id"
	},
	"abilities": {
		"path": DATA_ROOT + "abilities.json",
		"root_key": "abilities",
		"required_fields": ["id", "name"],
		"index_key": "id"
	},
	"statuses": {
		"path": DATA_ROOT + "statuses.json",
		"root_key": "statuses",
		"required_fields": ["id", "name"],
		"index_key": "id"
	},
	"terrain_types": {
		"path": DATA_ROOT + "terrain_types.json",
		"root_key": "terrain_types",
		"required_fields": ["id", "name"],
		"index_key": "id"
	},
	"relics": {
		"path": DATA_ROOT + "relics.json",
		"root_key": "relics",
		"required_fields": ["id", "name"],
		"index_key": "id"
	},
	"encounters": {
		"path": DATA_ROOT + "encounters.json",
		"root_key": "encounters",
		"required_fields": ["id", "name", "terrain_id"],
		"index_key": "id"
	},
	"expeditions": {
		"path": DATA_ROOT + "expeditions.json",
		"root_key": "expeditions",
		"required_fields": ["id", "name"],
		"index_key": "id"
	}
}

var prototype_rules: Dictionary = {}
var heroes: Dictionary = {}
var enemies: Dictionary = {}
var bosses: Dictionary = {}
var abilities: Dictionary = {}
var statuses: Dictionary = {}
var terrain_types: Dictionary = {}
var relics: Dictionary = {}
var encounters: Dictionary = {}
var expeditions: Dictionary = {}


func _ready() -> void:
	load_all()


func load_all() -> void:
	prototype_rules = {}
	heroes = {}
	enemies = {}
	bosses = {}
	abilities = {}
	statuses = {}
	terrain_types = {}
	relics = {}
	encounters = {}
	expeditions = {}

	for dataset_name in DATASETS.keys():
		var config: Dictionary = DATASETS[dataset_name]
		var data_path := String(config["path"])
		var root_key := String(config["root_key"])
		var required_fields: Array = config["required_fields"]
		var loaded_data: Variant = _load_json_file(data_path)

		if loaded_data == null:
			_assign_dataset(dataset_name, {})
			continue

		if dataset_name == "prototype_rules":
			if loaded_data is Dictionary:
				prototype_rules = loaded_data
			else:
				_report_error("%s must contain a JSON object at the top level." % data_path)
			continue

		if not (loaded_data is Dictionary):
			_report_error("%s must contain a JSON object with a '%s' array." % [data_path, root_key])
			_assign_dataset(dataset_name, {})
			continue

		if not loaded_data.has(root_key):
			_report_error("%s is missing the root key '%s'." % [data_path, root_key])
			_assign_dataset(dataset_name, {})
			continue

		var records: Variant = loaded_data[root_key]
		if not (records is Array):
			_report_error("%s key '%s' must be a JSON array." % [data_path, root_key])
			_assign_dataset(dataset_name, {})
			continue

		_assign_dataset(dataset_name, _index_records(dataset_name, data_path, records, required_fields))


func get_unit(unit_id: String) -> Dictionary:
	if heroes.has(unit_id):
		return heroes[unit_id]
	if enemies.has(unit_id):
		return enemies[unit_id]
	if bosses.has(unit_id):
		return bosses[unit_id]
	return {}


func get_ability(ability_id: String) -> Dictionary:
	return abilities.get(ability_id, {})


func get_terrain(terrain_id: String) -> Dictionary:
	return terrain_types.get(terrain_id, {})


func get_encounter(encounter_id: String) -> Dictionary:
	return encounters.get(encounter_id, {})


func get_expedition(expedition_id: String) -> Dictionary:
	return expeditions.get(expedition_id, {})


func _assign_dataset(dataset_name: String, value: Dictionary) -> void:
	match dataset_name:
		"heroes":
			heroes = value
		"enemies":
			enemies = value
		"bosses":
			bosses = value
		"abilities":
			abilities = value
		"statuses":
			statuses = value
		"terrain_types":
			terrain_types = value
		"relics":
			relics = value
		"encounters":
			encounters = value
		"expeditions":
			expeditions = value


func _load_json_file(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		_report_error("Missing data file: %s" % path)
		return null

	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		_report_error("Could not open data file: %s" % path)
		return null

	var raw_text := file.get_as_text()
	var json := JSON.new()
	var parse_error := json.parse(raw_text)
	if parse_error != OK:
		_report_error(
			"Invalid JSON in %s at line %d: %s" % [
				path,
				json.get_error_line(),
				json.get_error_message()
			]
		)
		return null

	return json.data


func _index_records(dataset_name: String, path: String, records: Array, required_fields: Array) -> Dictionary:
	var indexed_records: Dictionary = {}

	for i in records.size():
		var entry: Variant = records[i]
		if not (entry is Dictionary):
			_report_error("%s entry %d in %s must be a JSON object." % [dataset_name, i, path])
			continue

		if not _validate_required_fields(dataset_name, path, i, entry, required_fields):
			continue

		var entry_id := String(entry["id"])
		if indexed_records.has(entry_id):
			_report_error("Duplicate id '%s' in %s (%s entry %d)." % [entry_id, path, dataset_name, i])
			continue

		indexed_records[entry_id] = entry

	return indexed_records


func _validate_required_fields(dataset_name: String, path: String, index: int, entry: Dictionary, required_fields: Array) -> bool:
	for field_name in required_fields:
		if not entry.has(field_name):
			_report_error("Missing required field '%s' in %s (%s entry %d)." % [field_name, path, dataset_name, index])
			return false

		var value: Variant = entry[field_name]
		if value == null:
			_report_error("Null required field '%s' in %s (%s entry %d)." % [field_name, path, dataset_name, index])
			return false

		if value is String and String(value).strip_edges().is_empty():
			_report_error("Empty required field '%s' in %s (%s entry %d)." % [field_name, path, dataset_name, index])
			return false

	if not (entry["id"] is String) or String(entry["id"]).strip_edges().is_empty():
		_report_error("Missing ID in %s (%s entry %d)." % [path, dataset_name, index])
		return false

	if required_fields.has("stats") and not (entry["stats"] is Dictionary):
		_report_error("Field 'stats' must be an object in %s (%s id '%s')." % [path, dataset_name, entry["id"]])
		return false

	if required_fields.has("abilities") and not (entry["abilities"] is Array):
		_report_error("Field 'abilities' must be an array in %s (%s id '%s')." % [path, dataset_name, entry["id"]])
		return false

	if required_fields.has("terrain_id") and not (entry["terrain_id"] is String):
		_report_error("Field 'terrain_id' must be a string in %s (%s id '%s')." % [path, dataset_name, entry["id"]])
		return false

	return true


func _report_error(message: String) -> void:
	push_error("DataRegistry: %s" % message)
