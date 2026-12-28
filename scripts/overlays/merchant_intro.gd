class_name MerchantIntro
extends OverlayScreen

## The Merchant's first appearance, shown once after the tutorial loss: a few lines of
## speech, one per click, then `finished`. It only talks; TableController decides what
## happens next.

signal finished

## PLACEHOLDER wording, to be rewritten.
const LINES: Array[String] = [
	"Well, well. Fresh blood, and still breathing.",
	"Did you think the House plays fair? Its dice are loaded. They always are.",
	"Nobody beats this place on luck. But I can sell you an edge: better dice, a bigger hand, a trick or two.",
	"I take Coin, and I take Favor. Come and see me whenever you're done being robbed.",
]

var _speaker: Label
var _speech: Label
var _next_btn: Button
var _index := 0

func _ready() -> void:
	var box := _build_column(Color(0, 0, 0, 0.95), 18, 640.0)
	_speaker = UIStyle.label("THE MERCHANT", 28, UIStyle.TITLE_BLUE)
	box.add_child(_speaker)
	_speech = UIStyle.label("", 22, UIStyle.TEXT)
	_speech.autowrap_mode = TextServer.AUTOWRAP_WORD
	_speech.custom_minimum_size = Vector2(560, 120)
	_speech.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	box.add_child(_speech)
	_next_btn = UIStyle.button("CONTINUE", UIStyle.BUTTON_GREEN)
	_next_btn.pressed.connect(_advance)
	var row := CenterContainer.new()
	row.add_child(_next_btn)
	box.add_child(row)

func play() -> void:
	_index = 0
	_show_line()
	show()

func _advance() -> void:
	_index += 1
	if _index >= LINES.size():
		hide()
		finished.emit()
	else:
		_show_line()

func _show_line() -> void:
	_speech.text = LINES[_index]
	_next_btn.text = "CONTINUE" if _index < LINES.size() - 1 else "LEAVE HIM BE"
