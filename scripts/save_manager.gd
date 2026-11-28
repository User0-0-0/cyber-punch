extends Node

const SAVE_PATH := "user://savegame.cfg"
const SECTION := "game"


# Startup restore

func _ready() -> void:
	var error := load_game()
	if error != OK and error != ERR_FILE_NOT_FOUND:
		push_warning("Could not load save: %s" % error_string(error))


# Slot paths and save operations

func slot_path(slot_number: int) -> String:
	return SAVE_PATH if slot_number == 1 else "user://savegame_%d.cfg" % slot_number


func save_game(path: String = SAVE_PATH) -> Error:
	return _write_state(GameManager.to_save, path)


func load_game(path: String = SAVE_PATH, level_count := -1) -> Error:
	var data := read_save(path)
	var error: Error = data[&"error"]
	if error != OK:
		return error
	var level: int = data[&"current_level_index"]
	if level_count >= 0 and level >= level_count:
		return ERR_FILE_CORRUPT
	_apply_state(data[&"sfx_volume"], data[&"music_volume"], level, data[&"player_style"],
		data[&"unlocked_styles"])
	return OK


func reset_save(path: String = SAVE_PATH) -> Error:
	var defaults := GameManager.ToSave.new()
	var error := _write_state(defaults, path)
	if error == OK:
		_apply_state(defaults.sfx_volume, defaults.music_volume, defaults.current_level_index,
			defaults.player_style, defaults.get_unlocked_styles())
	return error


# File storage and validation

func _write_state(state: GameManager.ToSave, path: String) -> Error:
	var config := ConfigFile.new()
	config.set_value(SECTION, "sfx_volume", state.sfx_volume)
	config.set_value(SECTION, "music_volume", state.music_volume)
	config.set_value(SECTION, "current_level_index", state.current_level_index)
	config.set_value(SECTION, "player_style", state.player_style)
	config.set_value(SECTION, "unlocked_styles", state.get_unlocked_styles())

	var temporary_path := path + ".tmp"
	var error := config.save(temporary_path)
	if error != OK:
		return error
	error = DirAccess.rename_absolute(temporary_path, path)
	if error != OK:
		DirAccess.remove_absolute(temporary_path)
	return error


func read_save(path: String) -> Dictionary:
	var config := ConfigFile.new()
	var error := config.load(path)
	if error != OK:
		return {&"error": error}

	var sfx: Variant = config.get_value(SECTION, "sfx_volume", -1.0)
	var music: Variant = config.get_value(SECTION, "music_volume", -1.0)
	var level: Variant = config.get_value(SECTION, "current_level_index", -2)
	var style: Variant = config.get_value(SECTION, "player_style", -1)
	var unlocked: Variant = config.get_value(SECTION, "unlocked_styles", false)
	if not _is_valid_volume(sfx) or not _is_valid_volume(music):
		return {&"error": ERR_FILE_CORRUPT}
	if not level is int or level < -1 or not _is_valid_style(style) or not unlocked is Array:
		return {&"error": ERR_FILE_CORRUPT}

	var styles: Array[GameManager.Martial_arts] = []
	for value in unlocked:
		if not _is_valid_style(value):
			return {&"error": ERR_FILE_CORRUPT}
		styles.append(value as GameManager.Martial_arts)

	return {
		&"error": OK,
		&"sfx_volume": float(sfx),
		&"music_volume": float(music),
		&"current_level_index": level,
		&"player_style": style as GameManager.Martial_arts,
		&"unlocked_styles": styles,
	}


func _is_valid_volume(value: Variant) -> bool:
	return (value is float or value is int) and value >= 0.0 and value <= 1.0


func _is_valid_style(value: Variant) -> bool:
	return value is int and GameManager.STYLE_DATA.has(value)


# Restore live game state

func _apply_state(
	sfx: float, music: float, level: int, style: GameManager.Martial_arts,
	unlocked: Array[GameManager.Martial_arts]
) -> void:
	var state := GameManager.to_save
	state.sfx_volume = sfx
	state.music_volume = music
	state.current_level_index = level
	# Restore the full list in place so loading an older save can remove later unlocks.
	state._unlocked_styles.assign(unlocked)
	state.player_style = style
