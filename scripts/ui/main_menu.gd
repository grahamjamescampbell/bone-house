class_name MainMenu
extends Control

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	anchor_right = 1.0
	anchor_bottom = 1.0

	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 1)
	bg.anchor_right = 1.0
	bg.anchor_bottom = 1.0
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var center := CenterContainer.new()
	center.anchor_right = 1.0
	center.anchor_bottom = 1.0
	add_child(center)

	var vbox := VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 18)
	center.add_child(vbox)

	vbox.add_child(UIStyle.label("BONE HOUSE", 56, UIStyle.GOLD))
	vbox.add_child(UIStyle.label("you don't leave the table until the house says so", 16, UIStyle.MUTED))

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 20)
	vbox.add_child(spacer)

	var enter_btn := UIStyle.button("SIT AT THE TABLE", UIStyle.GOOD, Vector2(260, 48), 18)
	enter_btn.pressed.connect(_on_enter_pressed)
	vbox.add_child(enter_btn)

func _on_enter_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/table.tscn")
