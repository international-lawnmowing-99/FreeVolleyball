class_name UiLayout
extends Node

## Layout classes and UI scaling (U0, docs/ui-design.md §4.2–4.3, §11.2): the one place a
## screen asks which layout to use. The class comes from the window's width in base pixels
## after scaling, not from the device. The project does not stretch to a base resolution
## (stretch mode `disabled`, U0.1): the UI scale alone sets `content_scale_factor`, so the
## viewport's visible width is the window's width divided by the UI scale.
##
## Static calls answer for any node; `UiLayout.watch(node)` adds a helper child whose
## `layout_class_changed` fires when the window crosses a class boundary.

signal layout_class_changed(layout_class: int)

enum LayoutClass { COMPACT, MEDIUM, EXPANDED, WIDE }

## Lower bounds of each class in base px (§4.3).
const MEDIUM_FROM := 600.0
const EXPANDED_FROM := 1100.0
const WIDE_FROM := 1600.0
const CLASS_NAMES := ["Compact", "Medium", "Expanded", "Wide"]

## The UI scale's and text size's ranges (§4.2), as factors.
const UI_SCALE_MIN := 0.75
const UI_SCALE_MAX := 2.0
const TEXT_SCALE_MIN := 0.9
const TEXT_SCALE_MAX := 1.5

## The text size setting (§4.2), as a factor; `apply_text_scale` puts it on the project
## theme's font sizes (U1).
static var text_scale: float = 1.0

## The class for a width in base px.
static func class_for_width(width: float) -> int:
	if width >= WIDE_FROM:
		return LayoutClass.WIDE
	if width >= EXPANDED_FROM:
		return LayoutClass.EXPANDED
	if width >= MEDIUM_FROM:
		return LayoutClass.MEDIUM
	return LayoutClass.COMPACT

## The class `node`'s viewport has now (Expanded outside a tree).
static func layout_class(node: Node) -> int:
	if node == null or not node.is_inside_tree():
		return class_for_width(1280.0)
	return class_for_width(node.get_viewport().get_visible_rect().size.x)

## Applies the UI scale (§4.2) to a window: with stretch `disabled`, a base pixel is
## `content_scale_factor` physical pixels. Clamped to the setting's range.
static func apply_ui_scale(window: Window, scale: float) -> void:
	if window != null:
		window.content_scale_factor = clampf(scale, UI_SCALE_MIN, UI_SCALE_MAX)

## The base-px size a window of `window` physical px shows at UI scale `ui_scale` (§4.2).
static func base_size(window: Vector2i, ui_scale: float = 1.0) -> Vector2:
	return Vector2(window) / clampf(ui_scale, UI_SCALE_MIN, UI_SCALE_MAX)

## U0.1: the debug harness and the legacy 3D match scene keep absolute layouts made for a
## fixed 1920×1080 window, so they stretch their window to that base (as the project did
## before U0) instead of following the UI scale.
const LEGACY_BASE := Vector2i(1920, 1080)

static func stretch_to_legacy_base(window: Window) -> void:
	if window == null:
		return
	window.content_scale_size = LEGACY_BASE
	window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	window.content_scale_factor = 1.0

## The UI scale the platform asks for (§4.2), as a factor: the display scale where
## `DisplayServer.screen_get_scale()` reports one (macOS, Wayland, phones), 1.0 otherwise.
static func platform_ui_scale() -> float:
	if DisplayServer.get_name() == "headless":
		return 1.0
	var scale := DisplayServer.screen_get_scale()
	return scale if scale > 0.0 else 1.0

## Keeps the text size and rebuilds the theme's type roles with it (U1, ThemeTokens).
static func apply_text_scale(scale: float) -> void:
	var clamped := clampf(scale, TEXT_SCALE_MIN, TEXT_SCALE_MAX)
	if is_equal_approx(clamped, text_scale):
		return
	text_scale = clamped
	ThemeTokens.apply_text_scale(ThemeTokens.project_theme(), clamped)

## The screenshot tools' `--size=WxH` (docs/ui-design.md §11.4), or `default` without one.
static func size_arg(default: Vector2i) -> Vector2i:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--size="):
			var parts := arg.trim_prefix("--size=").split("x")
			if parts.size() == 2 and int(parts[0]) > 0 and int(parts[1]) > 0:
				return Vector2i(int(parts[0]), int(parts[1]))
	return default

## Sizes a tool's window: now, and again once the main loop has started, since the window
## takes the project's size when it is first shown and drops a size set before that.
static func size_window(window: Window, size: Vector2i) -> void:
	window.size = size
	(func() -> void: window.size = size).call_deferred()

## Adds a helper to `owner` that emits `layout_class_changed` when its viewport's class
## changes; connect to the returned node's signal.
static func watch(owner: Node) -> UiLayout:
	var helper := UiLayout.new()
	helper.name = "UiLayout"
	owner.add_child(helper)
	return helper

## The class this helper last saw.
var current: int = -1

func _ready() -> void:
	get_viewport().size_changed.connect(_check)
	current = layout_class(self)

func _check() -> void:
	var now := layout_class(self)
	if now != current:
		current = now
		layout_class_changed.emit(now)
