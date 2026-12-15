class_name ScreenFrame
extends ScrollContainer

## Holds the game's current screen (U0.1, docs/ui-design.md §4.2–4.3): the screen fills the
## window, and where the window is smaller than the screen's content (a phone in landscape
## before U6's Compact and Medium layouts), it scrolls instead of overlapping. A screen root is
## usually a plain Control (a background and a container laid over it), whose own minimum size
## ignores its children, so the frame gives it its children's largest minimum size.

func _init() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	child_entered_tree.connect(_on_child_entered)

## Shows `screen` (adding it if it has no parent).
func hold(screen: Control) -> void:
	if screen.get_parent() == null:
		add_child(screen)

func _on_child_entered(node: Node) -> void:
	if node is Control:
		var screen := node as Control
		screen.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		screen.size_flags_vertical = Control.SIZE_EXPAND_FILL
		for child in screen.get_children():
			if child is Control and not (child as Control).minimum_size_changed.is_connected(_fit.bind(screen)):
				(child as Control).minimum_size_changed.connect(_fit.bind(screen))
		_fit.call_deferred(screen)

func _fit(screen: Control) -> void:
	if not is_instance_valid(screen) or screen.get_parent() != self:
		return
	var needed := Vector2.ZERO
	for child in screen.get_children():
		if child is Control and (child as Control).visible:
			needed = needed.max((child as Control).get_combined_minimum_size())
	screen.custom_minimum_size = needed
