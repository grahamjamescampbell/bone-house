class_name DebugPanel
extends PanelContainer

## Developer-only controls, shown at the bottom of the sidebar. The
## table adds it only in debug builds (see TableController._build_debug_panel),
## so it never appears in an exported release. It holds the switches and says
## nothing about what they do: TableController reacts to the signals.

signal critical_hit_toggled(enabled: bool)
signal force_blades_toggled(enabled: bool)
signal replay_tutorial_pressed

var _critical_hit_toggle: CheckButton
var _blades_toggle: CheckButton

func _ready() -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.0, 0.0, 0.75)
	style.border_color = Color(0.9, 0.2, 0.2)
	style.set_border_width_all(1)
	style.set_content_margin_all(10)
	add_theme_stylebox_override("panel", style)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	add_child(box)
	box.add_child(UIStyle.label("DEBUG", 12, Color(0.9, 0.3, 0.3), false))

	_critical_hit_toggle = _add_toggle(box, "Critical Hit modifier")
	_critical_hit_toggle.toggled.connect(func(on: bool) -> void: critical_hit_toggled.emit(on))
	_blades_toggle = _add_toggle(box, "Fake rolls: all Blades")
	_blades_toggle.toggled.connect(func(on: bool) -> void: force_blades_toggled.emit(on))
	var replay := Button.new()
	replay.text = "Replay tutorial"
	replay.focus_mode = Control.FOCUS_NONE
	replay.add_theme_font_size_override("font_size", 14)
	replay.pressed.connect(func() -> void: replay_tutorial_pressed.emit())
	box.add_child(replay)

## Shows the modifier's real state without firing the signal (for when the run
## changes the modifier itself, e.g. buying it from the Merchant).
func set_critical_hit(enabled: bool) -> void:
	if _critical_hit_toggle.button_pressed != enabled:
		_critical_hit_toggle.set_pressed_no_signal(enabled)

func _add_toggle(parent: Control, text: String) -> CheckButton:
	var toggle := CheckButton.new()
	toggle.text = text
	toggle.focus_mode = Control.FOCUS_NONE
	toggle.add_theme_font_size_override("font_size", 14)
	parent.add_child(toggle)
	return toggle
