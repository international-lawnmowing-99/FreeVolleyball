class_name Toast
extends PanelContainer

## A toast (U2, docs/ui-design.md §8.7): confirms an action that leaves no other trace
## ("Lineup saved") for 4 s at the bottom of the view, then goes. Never carries an action the
## manager must take, and never an error (errors stay inline until resolved). A new toast
## replaces the one showing.

const DURATION := 4.0
const BOTTOM_GAP := 24.0

var label: Label
var timer: Timer

func _init() -> void:
	theme_type_variation = &"PanelToast"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	label = UiKit.label("", &"body")
	add_child(label)
	timer = Timer.new()
	timer.one_shot = true
	timer.wait_time = DURATION
	timer.autostart = true
	timer.timeout.connect(queue_free)
	add_child(timer)

## Shows `text` over `host` (bottom centre), replacing any toast there.
static func show_in(host: Control, text: String) -> Toast:
	for child in host.get_children():
		if child is Toast:
			child.queue_free()
	var toast := Toast.new()
	toast.label.text = text
	toast.accessibility_name = text
	toast.accessibility_live = AccessibilityServer.AccessibilityLiveMode.LIVE_POLITE
	toast.anchor_left = 0.5
	toast.anchor_right = 0.5
	toast.anchor_top = 1.0
	toast.anchor_bottom = 1.0
	toast.grow_horizontal = Control.GROW_DIRECTION_BOTH
	toast.grow_vertical = Control.GROW_DIRECTION_BEGIN
	toast.offset_top = -BOTTOM_GAP
	toast.offset_bottom = -BOTTOM_GAP
	host.add_child(toast)
	return toast
