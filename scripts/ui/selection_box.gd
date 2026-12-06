class_name SelectionBox
extends CanvasLayer
## Green frame drawn while the player drags with the left mouse button to select an area.
## PlayerController creates it and tells it where the frame is.

const FILL_COLOR: Color = Color(0.3, 1.0, 0.4, 0.12)
const BORDER_COLOR: Color = Color(0.4, 1.0, 0.5, 0.9)

var _fill: ColorRect
var _border: ReferenceRect


func _init() -> void:
	layer = 5
	_fill = ColorRect.new()
	_fill.color = FILL_COLOR
	_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fill)
	_border = ReferenceRect.new()
	_border.border_color = BORDER_COLOR
	_border.border_width = 1.5
	_border.editor_only = false
	_border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_border)
	hide_box()


## Shows the frame over `rect` (screen pixels).
func show_box(rect: Rect2) -> void:
	for control: Control in [_fill, _border]:
		control.position = rect.position
		control.size = rect.size
		control.visible = true


func hide_box() -> void:
	_fill.visible = false
	_border.visible = false
