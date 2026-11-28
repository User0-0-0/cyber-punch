extends RichTextLabel

signal completion_printed

const COMMANDS: Array[String] = [
	"protocol init --profile arena\n[OK] Arena protocols initialized.",
	"bus sync --scope local\n[OK] System module clocks aligned.",
	"module exchange --from combat --to telemetry\n[OK] Telemetry synchronized.",
	"sensor reconcile --source ring\n[OK] Ring sensor records verified.",
	"encounter verify --zone active\n[OK] No active hostiles in combat zone.",
	"checkpoint seal --run arena\n[OK] Encounter record sealed.",
	"loadout index --source combat_app\n[OK] Fighting styles indexed.",
	"mission report --status complete\n[OK] Completion confirmed.",
]
const LEVEL_COMPLETE := """
#     ##### #   # ##### #
#     #     #   # #     #
#     ####  #   # ####  #
#     #      # #  #     #
##### #####   #   ##### #####

 ####  ###  #   # ####  #     ##### ##### #####
#     #   # ## ## #   # #     #       #   #
#     #   # # # # ####  #     ####    #   ####
#     #   # #   # #     #     #       #   #
 ####  ###  #   # #     ##### #####   #   #####
"""
const TERMINAL_FONT_SIZE := 20
const CHARACTERS_PER_SECOND := 100.0


# Initialization

func _ready() -> void:
	resized.connect(_fit_terminal_font)
	_fit_terminal_font()


# Completion sequence

func play_completion() -> void:
	clear()
	for entry in COMMANDS:
		var lines := entry.split("\n")
		add_text("FrontierCentral> ")
		await _type_line(lines[0])
		add_text("\n%s\n\n" % lines[1])
		await get_tree().create_timer(0.14, false).timeout

	add_text(LEVEL_COMPLETE)
	await get_tree().create_timer(1.0, false).timeout
	add_text("\n")
	await _type_line(">combat_app start")
	await get_tree().create_timer(0.7, false).timeout
	completion_printed.emit()


func _type_line(line: String) -> void:
	visible_characters = get_total_character_count()
	add_text(line)
	var typing := create_tween()
	typing.tween_property(self, "visible_characters", get_total_character_count(), line.length() / CHARACTERS_PER_SECOND)
	await typing.finished
	visible_characters = -1


# Terminal layout

func _fit_terminal_font() -> void:
	var font := get_theme_font(&"normal_font")
	var art_width := 0.0
	for line in LEVEL_COMPLETE.split("\n"):
		var line_width := font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, TERMINAL_FONT_SIZE).x
		art_width = maxf(art_width, line_width)
	var fit := (size.x - get_v_scroll_bar().get_combined_minimum_size().x - 4.0) / art_width
	add_theme_font_size_override(&"normal_font_size", clampi(floori(TERMINAL_FONT_SIZE * fit), 8, TERMINAL_FONT_SIZE))
