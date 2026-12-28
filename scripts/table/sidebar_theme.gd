class_name SidebarTheme
extends Resource

## Every colour in the sidebar, in one file. A floor or a boss table gets its own
## look by handing the Sidebar a different SidebarTheme (Sidebar.apply_theme):
## save a copy of data/ui/sidebar_default.tres, change the colours, and use it.
## Each block has its own fill, border, label and value colours. (Buttons are not
## themed: every button in the game uses the shared look in UIStyle.)

## The big panel behind everything, and its edge.
@export var background_fill := Color(0.09, 0.09, 0.11)
@export var background_edge := Color(0.62, 0.5, 0.2)

## The status message. Only `fill`, `border` and `value` (the text) are used.
@export var message: SidebarBlockColors
## The block holding the buttons. Only `fill` and `border` are used.
@export var buttons_block: SidebarBlockColors
@export var skulls: SidebarBlockColors
@export var coin: SidebarBlockColors
@export var favor: SidebarBlockColors

func _init() -> void:
	message = SidebarBlockColors.make(UIStyle.PANEL_BORDER, UIStyle.TEXT)
	buttons_block = SidebarBlockColors.make(UIStyle.PANEL_BORDER, UIStyle.TEXT)
	skulls = SidebarBlockColors.make(Color(0.7, 0.22, 0.2), Face.color_of(Face.Kind.SKULL))
	coin = SidebarBlockColors.make(Color(0.7, 0.58, 0.25), Face.color_of(Face.Kind.COIN))
	favor = SidebarBlockColors.make(Color(0.55, 0.4, 0.72), Face.color_of(Face.Kind.FAVOR))
