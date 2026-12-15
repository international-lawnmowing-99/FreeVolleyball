class_name ThemeTokens
extends RefCounted

## The design tokens of docs/ui-design.md §7.2–7.4 (U1): colours per theme, type roles,
## spacing and radii, and the text/surface pairs the contrast test checks (§10.1). The project
## theme (`res://ui/theme/game_theme.tres`) is generated from these by ThemeBuilder
## (`tools/ui/build_theme.gd`); change a token here, then rebuild.

## Colours per theme (§7.2). Only the dark theme ships; a light theme adds a dictionary with
## the same keys (the contrast test checks every theme listed).
const THEMES := {
	&"dark": {
		&"surface.0": Color("#0E1116"),
		&"surface.1": Color("#161B22"),
		&"surface.2": Color("#1F2630"),
		&"surface.3": Color("#2A3340"),
		&"line": Color("#313B49"),
		&"text.primary": Color("#E8ECF1"),
		&"text.secondary": Color("#A7B0BC"),
		&"text.disabled": Color("#6B7684"),
		&"accent": Color("#F2B544"),
		&"accent.text": Color("#1A1300"),
		&"positive": Color("#3FB97A"),
		&"negative": Color("#E5534B"),
		&"caution": Color("#E0A23B"),
		&"info": Color("#4F9CF0"),
		&"estimate": Color("#9C8CF2"),
		&"focus": Color("#FFFFFF"),
	},
}

## The theme in use.
static var current: StringName = &"dark"

## A colour token's value in `theme_name` (the current theme by default).
static func color(token: StringName, theme_name: StringName = &"") -> Color:
	var colours: Dictionary = THEMES[theme_name if theme_name != &"" else current]
	assert(colours.has(token), "unknown colour token %s" % token)
	return colours.get(token, Color.MAGENTA)

## Font files (§7.3; SIL OFL, licences beside them).
const FONT_REGULAR := "res://ui/fonts/Inter-Regular.ttf"
const FONT_MEDIUM := "res://ui/fonts/Inter-Medium.ttf"
const FONT_SEMIBOLD := "res://ui/fonts/Inter-SemiBold.ttf"
const FONT_DISPLAY := "res://ui/fonts/BarlowCondensed-SemiBold.ttf"
## Fallbacks for scripts Inter lacks (§10.2): system fonts by name, so nothing big is bundled
## (Noto Sans CJK and Arabic are bundled when a locale needs them, U9).
const FALLBACK_SYSTEM_FONTS: PackedStringArray = ["Noto Sans", "Noto Sans CJK SC", "Noto Sans CJK JP",
	"Noto Sans CJK KR", "Noto Sans Arabic", "Noto Sans Hebrew", "Noto Sans Devanagari", "Noto Sans Thai", "sans-serif"]
## The match log's monospaced face (system fonts by name).
const MONO_SYSTEM_FONTS: PackedStringArray = ["JetBrains Mono", "DejaVu Sans Mono", "Consolas", "Menlo", "monospace"]

## Type roles (§7.3): face, size and line height in base px. `numeric` is the body with
## tabular figures (OpenType `tnum`).
const TYPE := {
	&"display": {"font": FONT_DISPLAY, "size": 40, "line": 44},
	&"title": {"font": FONT_SEMIBOLD, "size": 24, "line": 32},
	&"heading": {"font": FONT_SEMIBOLD, "size": 18, "line": 24},
	&"body": {"font": FONT_REGULAR, "size": 15, "line": 22},
	&"label": {"font": FONT_MEDIUM, "size": 13, "line": 18},
	&"caption": {"font": FONT_REGULAR, "size": 12, "line": 16},
}
const MIN_TEXT_SIZE := 12

## Spacing (§7.4): a 4 px grid, `space.1` to `space.7`.
const SPACE := [0, 4, 8, 12, 16, 24, 32, 48]
## Panel padding (12 on Compact), groups within a panel, related items.
const PANEL_PADDING := 16
const PANEL_PADDING_COMPACT := 12
const GROUP_GAP := 24
const ITEM_GAP := 8
## Corner radii (§7.4): controls, cards and sheets (badges and chips are fully round).
const RADIUS_CONTROL := 6
const RADIUS_CARD := 10
## The focus ring (§7.6): width and offset.
const FOCUS_WIDTH := 2
const FOCUS_OFFSET := 2

static func space(step: int) -> int:
	return SPACE[clampi(step, 0, SPACE.size() - 1)]

## The intended text/icon-on-surface pairs (§10.1): [foreground, background, minimum ratio].
## Text needs 4.5:1 (3:1 at 18 px and over); icons, focus rings and control borders 3:1.
const CONTRAST_PAIRS := [
	[&"text.primary", &"surface.0", 4.5], [&"text.primary", &"surface.1", 4.5],
	[&"text.primary", &"surface.2", 4.5], [&"text.primary", &"surface.3", 4.5],
	[&"text.secondary", &"surface.0", 4.5], [&"text.secondary", &"surface.1", 4.5],
	[&"text.secondary", &"surface.2", 4.5], [&"text.secondary", &"surface.3", 4.5],
	[&"accent.text", &"accent", 4.5], [&"accent", &"surface.0", 4.5], [&"accent", &"surface.1", 4.5],
	[&"positive", &"surface.1", 4.5], [&"negative", &"surface.1", 4.5],
	[&"caution", &"surface.1", 4.5], [&"info", &"surface.1", 4.5], [&"estimate", &"surface.1", 4.5],
	[&"negative", &"surface.0", 4.5], [&"positive", &"surface.0", 4.5],
	[&"focus", &"surface.0", 3.0], [&"focus", &"surface.3", 3.0],
]

## WCAG 2.2 contrast ratio of two opaque colours.
static func contrast_ratio(a: Color, b: Color) -> float:
	var la := _luminance(a)
	var lb := _luminance(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)

static func _luminance(c: Color) -> float:
	var channels := [c.r, c.g, c.b]
	for i in range(3):
		var v: float = channels[i]
		channels[i] = v / 12.92 if v <= 0.04045 else pow((v + 0.055) / 1.055, 2.4)
	return 0.2126 * channels[0] + 0.7152 * channels[1] + 0.0722 * channels[2]

## The project's theme (the generated one), or null outside a project with one.
static func project_theme() -> Theme:
	return ThemeDB.get_project_theme()

## Puts the text size setting (§4.2) on `theme`'s font sizes, at runtime: each type role's
## size times `factor`, never under the minimum (U1 adjusts the loaded theme in place
## rather than rebuilding it).
static func apply_text_scale(theme: Theme, factor: float) -> void:
	if theme == null:
		return
	theme.default_font_size = scaled_size(&"body", factor)
	for entry in ThemeBuilder.font_size_roles():
		theme.set_font_size(entry[2], entry[0], scaled_size(entry[1], factor))

static func scaled_size(role: StringName, factor: float) -> int:
	return maxi(MIN_TEXT_SIZE, roundi(int(TYPE[role]["size"]) * factor))
