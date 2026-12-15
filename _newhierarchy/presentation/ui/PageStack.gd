class_name PageStack
extends Container

## Pages shown one at a time, chosen by index, with no tab bar of their own (U3: the office's
## destinations, which its navigation rail chooses, docs/ui-design.md §5.2). It keeps
## TabContainer's `current_tab`, `tab_changed` and `get_current_tab_control()`, and switches
## at once, also outside the scene tree, where a TabContainer waits for its tab bar.

signal tab_changed(tab: int)

var current_tab: int = 0: set = set_current_tab

func _init() -> void:
	child_order_changed.connect(_on_children_changed)

func set_current_tab(index: int) -> void:
	if index < 0 or index >= get_child_count():
		return
	var changed := index != current_tab
	current_tab = index
	_show()
	if changed:
		tab_changed.emit(index)

func get_current_tab_control() -> Control:
	return get_child(current_tab) as Control if current_tab < get_child_count() else null

func _on_children_changed() -> void:
	for child in get_children():
		if child is Control and not (child as Control).minimum_size_changed.is_connected(update_minimum_size):
			(child as Control).minimum_size_changed.connect(update_minimum_size)
	current_tab = clampi(current_tab, 0, maxi(get_child_count() - 1, 0))
	_show()

func _show() -> void:
	for index in range(get_child_count()):
		var child := get_child(index) as Control
		if child != null:
			child.visible = index == current_tab
	update_minimum_size()
	queue_sort()

func _get_minimum_size() -> Vector2:
	var page := get_current_tab_control()
	return page.get_combined_minimum_size() if page != null else Vector2.ZERO

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and child_order_changed.is_connected(_on_children_changed):
		child_order_changed.disconnect(_on_children_changed)
	if what == NOTIFICATION_SORT_CHILDREN:
		for child in get_children():
			if child is Control:
				fit_child_in_rect(child as Control, Rect2(Vector2.ZERO, size))
