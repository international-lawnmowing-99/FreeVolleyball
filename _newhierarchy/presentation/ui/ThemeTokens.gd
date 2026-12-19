class_name ThemeTokens
extends RefCounted

## The design tokens of docs/ui-design.md §7.2–7.4 (U1, U10): colours per theme, type roles,
## spacing and radii, and the text/surface pairs the contrast test checks (§10.1). The project
## theme (`res://ui/theme/game_theme.tres`) is generated from these by ThemeBuilder
## (`tools/ui/build_theme.gd`); change a token here, then rebuild.

## Colours per theme (§7.2). Only the dark theme ships; a light theme adds a dictionary with
## the same keys (the contrast test checks every theme listed). U10 (decision 97, "Night
## court") re-tinted the surfaces, lines and text from neutral greys to ink blue and added
## `surface.sunken`, the darkest surface (the rail, the bottom bar, the match's transport bar).
const THEMES := {
	&"dark": {
		&"surface.sunken": Color("#070C16"),
		&"surface.0": Color("#0B1220"),
		&"surface.1": Color("#111A2C"),
		&"surface.2": Color("#18243A"),
		&"surface.3": Color("#22304A"),
		&"line": Color("#24324A"),
		&"text.primary": Color("#EEF2F7"),
		&"text.secondary": Color("#A9B4C4"),
		&"text.disabled": Color("#6E7A8E"),
		&"accent": Color("#F2B544"),
		&"accent.text": Color("#1A1300"),
		&"positive": Color("#3FB97A"),
		&"negative": Color("#E5534B"),
		&"caution": Color("#E0A23B"),
		&"info": Color("#4F9CF0"),
		&"estimate": Color("#9C8CF2"),
		## Estimate text in the display face on `surface.1` (§7.2), a step lighter.
		&"estimate.display": Color("#B3A7F5"),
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

## Font files (§7.3; SIL OFL, licences beside them). Saira is one variable family (weight and
## width axes) with a matching italic file; the display roles pick their weight and width 75
## ("Saira Condensed") with a FontVariation each (ThemeBuilder.display_font).
const FONT_REGULAR := "res://ui/fonts/Inter-Regular.ttf"
const FONT_MEDIUM := "res://ui/fonts/Inter-Medium.ttf"
const FONT_SEMIBOLD := "res://ui/fonts/Inter-SemiBold.ttf"
const FONT_DISPLAY := "res://ui/fonts/Saira-Variable.ttf"
const FONT_DISPLAY_ITALIC := "res://ui/fonts/Saira-Italic-Variable.ttf"
## Saira's width for every display role (§7.3: "Saira Condensed" is width 75).
const DISPLAY_WIDTH := 75.0
## Saira's vertical metrics, per em (from the font's hhea and OS/2 tables): ascent, descent
## and cap height. The display roles trim the font's tall line box to their line height
## around the capitals (display_trim), since they are only ever set in capitals.
const SAIRA_ASCENT := 1.135
const SAIRA_DESCENT := 0.439
const SAIRA_CAP_HEIGHT := 0.688
## Fallbacks for scripts Inter lacks (§10.2): system fonts by name, so nothing big is bundled
## (Noto Sans CJK and Arabic are bundled when a locale needs them, U9).
const FALLBACK_SYSTEM_FONTS: PackedStringArray = ["Noto Sans", "Noto Sans CJK SC", "Noto Sans CJK JP",
	"Noto Sans CJK KR", "Noto Sans Arabic", "Noto Sans Hebrew", "Noto Sans Devanagari", "Noto Sans Thai", "sans-serif"]
## The match log's monospaced face (system fonts by name).
const MONO_SYSTEM_FONTS: PackedStringArray = ["JetBrains Mono", "DejaVu Sans Mono", "Consolas", "Menlo", "monospace"]

## Type roles (§7.3): face, size and line height in base px. `numeric` is the body with
## tabular figures (OpenType `tnum`). The display roles (U10) also give Saira's `weight`,
## whether they are `italic`, and `tracking` (letter spacing as a fraction of the size); they
## are set in capitals by the label (UiKit.set_role), never in the strings. Display XL's size
## is its smallest; the wordmark and title headlines ask for bigger ones (up to 124,
## UiKit.display_label) at a line of 0.9 × size.
const TYPE := {
	&"display_xl": {"font": FONT_DISPLAY_ITALIC, "size": 48, "line": 43, "weight": 800, "italic": true},
	&"display": {"font": FONT_DISPLAY, "size": 40, "line": 44, "weight": 700},
	&"title": {"font": FONT_DISPLAY, "size": 28, "line": 32, "weight": 700},
	&"section": {"font": FONT_DISPLAY, "size": 16, "line": 20, "weight": 600, "tracking": 0.12},
	&"heading": {"font": FONT_SEMIBOLD, "size": 18, "line": 24},
	&"body": {"font": FONT_REGULAR, "size": 15, "line": 22},
	&"label": {"font": FONT_MEDIUM, "size": 13, "line": 18},
	&"caption": {"font": FONT_REGULAR, "size": 12, "line": 16},
}
const MIN_TEXT_SIZE := 12
## The roles set in Saira, in capitals (§7.3).
const DISPLAY_ROLES: Array[StringName] = [&"display_xl", &"display", &"title", &"section"]
## The Title role's size and line in the club band (§7.3: 38 / 40).
const TITLE_BAND_SIZE := 38
const TITLE_BAND_LINE := 40

static func is_display_role(role: StringName) -> bool:
	return DISPLAY_ROLES.has(role)

## How much to trim Saira's line box (spacing_top, spacing_bottom, in px; negative trims) so
## a line of capitals at `size` is `line` tall with the capitals centred in it.
static func display_trim(size: int, line: int) -> Vector2i:
	var around := (line - SAIRA_CAP_HEIGHT * size) / 2.0
	return Vector2i(roundi(around - (SAIRA_ASCENT - SAIRA_CAP_HEIGHT) * size), roundi(around - SAIRA_DESCENT * size))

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
## The slant (§7.4, decision 97): edges cut about 15° from vertical, as StyleBoxFlat's skew
## (the horizontal shift per unit of height, tan 15°). The wordmark's slash shares it.
const SLANT_DEGREES := 15.0
const SLANT := 0.268
## A mode tile's cut corner (§6.1), in px.
const CUT_CORNER := 22
## The one large soft shadow of identity surfaces (§7.4): offset down, blur, black at 45 %.
const SHADOW_OFFSET := 24
const SHADOW_SIZE := 60
const SHADOW_ALPHA := 0.45
## The mesh (§7.4): the net's diamond mesh, 1 px lines at ±45°, 18–22 px apart, white at
## 5–7 %; and the arena light's warm white beams at 10 %.
const MESH_PITCH := 22.0
const MESH_OPACITY := 0.06
const BEAM_OPACITY := 0.10
## The motion language's office parts (§7.9), in seconds and px.
const STAGGER_STEP := 0.04
const STAGGER_RISE := 12.0
const ENTER_TIME := 0.3
const WIPE_TIME := 0.35
const WIPE_FADE_TIME := 0.15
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
	# U10: the sunken surface (rail, bottom bar) and the display estimate.
	[&"text.primary", &"surface.sunken", 4.5], [&"text.secondary", &"surface.sunken", 4.5],
	[&"accent", &"surface.sunken", 4.5], [&"focus", &"surface.sunken", 3.0],
	[&"estimate.display", &"surface.1", 4.5], [&"text.disabled", &"surface.sunken", 3.0],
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
