extends RefCounted

## The layout test's check (U0, docs/ui-design.md §11.5): lists visible controls that leave
## their parent's rect or overlap a visible sibling. Controls lay out only inside the tree, with
## frames, which tests run without, so `layout_probe.gd` mounts the screens in a process of
## its own and layout_test.gd reads what it prints.
##
## Pragmatic on purpose:
## - only `get_children()` (not a control's internal children, such as a Tree's scroll bars),
##   and nothing below a Window (popups);
## - a ScrollContainer's content may be larger than it (that is what scrolling is for), and a
##   parent that clips its contents may hold larger children (they are cut, not overlapping);
## - siblings that cover their whole parent are layers (a background, a full-rect page) and are
##   not checked against the others; nor are controls with no area;
## - half a pixel of tolerance for rounding.

const TOLERANCE := 0.5

## The four window sizes of U0's "done when", and the base-px size each gives under the
## project's stretch (`canvas_items`, `expand`, a 1280×720 base, UI scale 100 %).
const WINDOW_SIZES: Array[Vector2i] = [Vector2i(1280, 800), Vector2i(1920, 1080), Vector2i(2560, 1080), Vector2i(844, 390)]

static func base_size(window: Vector2i, ui_scale: float = 1.0) -> Vector2:
	var base := Vector2(1280, 720)
	var stretch := minf(window.x / base.x, window.y / base.y) * ui_scale
	return Vector2(window) / stretch

## The problems found under `root`: one line each, naming the controls by path.
static func problems(root: Control) -> Array[String]:
	var found: Array[String] = []
	_check(root, root, found)
	return found

static func _check(control: Control, root: Control, found: Array[String]) -> void:
	var rect := control.get_global_rect()
	var children: Array[Control] = []
	for child in control.get_children():
		if child is Control and (child as Control).is_visible_in_tree():
			children.append(child)
	var layers := {}
	for child in children:
		var r := child.get_global_rect()
		if r.size.x <= TOLERANCE or r.size.y <= TOLERANCE:
			continue
		if not (control is ScrollContainer) and not control.clip_contents and not _inside(r, rect):
			found.append("%s leaves its parent (%s outside %s)" % [_name(child, root), r, rect])
		if r.grow(TOLERANCE).encloses(rect):
			layers[child] = true
	for i in range(children.size()):
		var a := children[i]
		if layers.has(a):
			continue
		var ra := a.get_global_rect()
		for j in range(i + 1, children.size()):
			var b := children[j]
			if layers.has(b):
				continue
			var overlap := ra.intersection(b.get_global_rect())
			if overlap.size.x > TOLERANCE and overlap.size.y > TOLERANCE:
				found.append("%s overlaps %s" % [_name(a, root), _name(b, root)])
	for child in children:
		_check(child, root, found)

static func _inside(r: Rect2, parent: Rect2) -> bool:
	return parent.grow(TOLERANCE).encloses(r)

static func _name(control: Control, root: Control) -> String:
	var label := str(root.get_path_to(control))
	if control is Label or control is Button:
		label += " \"%s\"" % str(control.get("text")).left(30)
	return label
