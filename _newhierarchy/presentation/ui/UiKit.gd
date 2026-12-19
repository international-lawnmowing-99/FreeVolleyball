class_name UiKit
extends RefCounted

## Small builders the screens use instead of per-node theme overrides (U1, docs/ui-design.md
## §11.1–11.2): a label in a type role (§7.3) and a tone (a colour token, §7.2), a screen's
## background. Only code in presentation/ui/ sets overrides, and only from tokens; the
## components (U2: UiButton, DataTable, StatusBadge, …) live beside it.
##
## U10 (decision 97, "Night court") adds the identity layer, which screens ask for here and
## never build themselves (§11.1): the club's colours (club_colours), club gradients, the
## slant (slant_box, tag), the one large soft shadow, backdrops with the mesh and light
## (backdrop, IdentityLayer), display labels at Display XL's bigger sizes, and the office's
## staggered entrances (§7.9).

## U4: the settings every screen reads (GameSettings.apply_display sets them): no pulses or
## slides (docs/ui-design.md §7.9), and the developer overlay with engine detail (§3, 10).
static var reduced_motion := false
static var show_debug := false

## The theme type variation for each type role ("" is the plain Label: body).
const ROLE_VARIATION := {
	&"display_xl": &"LabelDisplayXL", &"display": &"LabelDisplay", &"title": &"LabelTitle",
	&"section": &"LabelSection", &"heading": &"LabelHeading",
	&"body": &"", &"label": &"LabelField", &"caption": &"LabelCaption", &"numeric": &"LabelNumeric",
}
## The colour each role's variation already has.
const ROLE_TONE := {&"label": &"text.secondary", &"caption": &"text.secondary", &"section": &"text.secondary"}

## A label in `role` (a key of ROLE_VARIATION) and `tone` (a colour token; "" keeps the role's).
static func label(text: String, role: StringName = &"body", tone: StringName = &"",
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var made := Label.new()
	made.text = text
	made.horizontal_alignment = align
	set_role(made, role, tone)
	return made

## Puts `control` (a Label) in `role` and `tone`. The display roles (§7.3) set the label in
## capitals: the strings stay in sentence case for translation.
static func set_role(control: Control, role: StringName, tone: StringName = &"") -> void:
	if control is Label:
		(control as Label).uppercase = ThemeTokens.is_display_role(role)
	if role == &"body" and tone == &"text.secondary":
		control.theme_type_variation = &"LabelSecondary"
		control.remove_theme_color_override(&"font_color")
		return
	control.theme_type_variation = ROLE_VARIATION.get(role, &"")
	set_tone(control, tone, ROLE_TONE.get(role, &"text.primary"))

## Colours `control`'s text with the token `tone`; "" (or the variation's own `default`)
## removes the override.
static func set_tone(control: Control, tone: StringName, default: StringName = &"text.primary") -> void:
	if tone == &"" or tone == default:
		control.remove_theme_color_override(&"font_color")
	else:
		control.add_theme_color_override(&"font_color", ThemeTokens.color(tone))

## A screen's background: the window surface (`surface.0`), covering its parent.
static func background() -> Panel:
	var panel := Panel.new()
	panel.theme_type_variation = &"PanelBackground"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return panel

# --- U10: display type at any size ---------------------------------------------------------

## A label in a display role (§7.3) at `size` px (0: the role's own), with its line height
## scaled from the role's (or `line`), in capitals. Display XL runs from 48 to 124.
static func display_label(text: String, role: StringName = &"display_xl", size: int = 0, line: int = 0,
		align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var made := label(text, role, &"", align)
	if size > 0:
		set_display_size(made, role, size, line)
	return made

## Sets a display-role label's size (and line) by giving it the role's font at that size.
static func set_display_size(control: Label, role: StringName, size: int, line: int = 0) -> void:
	control.add_theme_font_override(&"font", ThemeBuilder.display_font(role, size, line))
	control.add_theme_font_size_override(&"font_size", size)

## A numeral drawn only in outline, as the title's art carries the date (§6.1): Display XL at
## `size`, its outline in `colour`, its fill clear.
static func outline_numeral(text: String, size: int, colour: Color) -> Label:
	var made := display_label(text, &"display_xl", size, roundi(size * 0.8), HORIZONTAL_ALIGNMENT_RIGHT)
	paint(made, Color(0, 0, 0, 0))
	made.add_theme_color_override(&"font_outline_color", colour)
	made.add_theme_constant_override(&"outline_size", 3)
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return made

## Colours `control`'s text with a colour that is not a token: a club's (club_colours), which
## comes from the club's data at runtime (§7.2).
static func paint(control: Control, colour: Color) -> void:
	control.add_theme_color_override(&"font_color", colour)

# --- U10: the club's colours (§7.2) ----------------------------------------------------------

## The frames' club (teal), until U7 gives every club its colours. `deep` and `glow` are the
## frames' own values.
const FALLBACK_CLUB := {"primary": Color("#16B3A3"), "secondary": Color("#0B2545"), "deep": Color("#0B2545"), "glow": Color("#5FF2E0")}
## The frames' second club (crimson), for the other side of a poster until U7.
const FALLBACK_RIVAL := {"primary": Color("#C8213A"), "secondary": Color("#3A0A14"), "deep": Color("#3A0A14"), "glow": Color("#FF8A9B")}

## The club tokens of `club` (§7.2): primary, secondary, deep (the dark end of its gradients),
## mid (the primary darkened until body text reads on it, the light end of its gradients) and
## glow (the primary lightened for rim light, edges and the You tag).
## U7 replaces the source: today no club has colours, so every club gets the frames' teal, and
## `rival` (the other side of a poster or a match) gets the frames' crimson so the two halves
## differ. With U7's ClubTokens this becomes one call, and `rival` goes to the clash rule.
static func club_colours(club: Variant = null, rival: bool = false) -> Dictionary:
	if club is ClubData and (club as ClubData).identity != null:
		# U7's identity: its tokens (ClubTokens), and the crest recipe for the crest's drawing.
		var tokens := ClubTokens.for_club(club)
		var colours := club_colours_from(tokens["primary"], tokens["secondary"], tokens["deep"], tokens["glow"])
		colours["recipe"] = (club as ClubData).identity.crest
		return colours
	var base: Dictionary = FALLBACK_RIVAL if rival else FALLBACK_CLUB
	return club_colours_from(base["primary"], base["secondary"], base["deep"], base["glow"])

## The opponent's tokens on a poster or matchup beside `ours`: when the two primaries are too
## close to tell apart (ClubTokens' CIEDE2000 rule), the away side shows its secondary colour.
static func rival_colours(ours: Dictionary, theirs: Dictionary) -> Dictionary:
	if ClubTokens.distinguishable(ours["primary"], theirs["primary"]):
		return theirs
	var swapped := club_colours_from(theirs["secondary"], theirs["primary"])
	if theirs.has("recipe"):
		swapped["recipe"] = theirs["recipe"]
	return swapped

## The club tokens made from a primary and a secondary colour; `deep` and `glow` are derived
## when not given (the gallery's pale and dark test clubs, and U7's generated clubs).
static func club_colours_from(primary: Color, secondary: Color, deep: Color = Color(0, 0, 0, 0),
		glow: Color = Color(0, 0, 0, 0)) -> Dictionary:
	if deep.a == 0.0:
		deep = Color.from_ok_hsl(primary.ok_hsl_h, minf(primary.ok_hsl_s, 0.7), 0.17)
	var text := ThemeTokens.color(&"text.primary")
	var mid := primary
	for _step in range(40):
		if ThemeTokens.contrast_ratio(text, mid) >= 4.5:
			break
		mid = mid.darkened(0.05)
	if glow.a == 0.0:
		# The primary's hue, kept saturated, made lighter until it reads on the window surface:
		# a navy club glows light blue, not grey.
		var lightness := maxf(primary.ok_hsl_l, 0.55)
		glow = Color.from_ok_hsl(primary.ok_hsl_h, maxf(primary.ok_hsl_s, 0.65), lightness)
		for _step in range(40):
			if ThemeTokens.contrast_ratio(glow, ThemeTokens.color(&"surface.0")) >= 4.5 or lightness >= 0.97:
				break
			lightness += 0.03
			glow = Color.from_ok_hsl(primary.ok_hsl_h, maxf(primary.ok_hsl_s, 0.65), lightness)
	return {"primary": primary, "secondary": secondary, "deep": deep, "mid": mid, "glow": glow,
		"on_glow": ThemeTokens.color(&"surface.sunken")}

## A club's initials for its crest placeholder ("Valdora Volley" -> "VV", up to three).
static func initials(name: String) -> String:
	var letters := ""
	for word in name.split(" ", false):
		if letters.length() < 3 and word.length() > 0 and word[0] == word[0].to_upper() and not word[0].is_valid_int():
			letters += word[0]
	return letters if letters != "" else name.left(2).to_upper()

# --- U10: gradients, the slant and the shadow (§7.2, §7.4) ---------------------------------

## A linear gradient as a texture: `stops` is [offset, Color] pairs, `angle` in degrees as CSS
## gives it (0 up, 90 right, 180 down).
static func gradient(stops: Array, angle: float = 110.0) -> GradientTexture2D:
	var colours := Gradient.new()
	colours.offsets = PackedFloat32Array(stops.map(func(stop: Array) -> float: return float(stop[0])))
	colours.colors = PackedColorArray(stops.map(func(stop: Array) -> Color: return stop[1]))
	var texture := GradientTexture2D.new()
	texture.gradient = colours
	texture.width = 256
	texture.height = 64
	var direction := Vector2(sin(deg_to_rad(angle)), -cos(deg_to_rad(angle)))
	texture.fill_from = Vector2(0.5, 0.5) - direction * 0.5
	texture.fill_to = Vector2(0.5, 0.5) + direction * 0.5
	return texture

## A radial glow as a texture: `inner` at the centre fading to `outer`.
static func radial(inner: Color, outer: Color, reach: float = 1.0) -> GradientTexture2D:
	var texture := gradient([[0.0, inner], [reach, outer]])
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.width = 256
	texture.height = 256
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	return texture

## A club's gradient (§7.2): from `club.deep` to its mid colour at 100–120°, optionally fading
## into `fade_to` (the band fades into `surface.0`) from `fade_at`.
static func club_gradient(colours: Dictionary, angle: float = 110.0, fade_to: Color = Color(0, 0, 0, 0), fade_at: float = 0.4) -> GradientTexture2D:
	if fade_to.a == 0.0:
		return gradient([[0.0, colours["deep"]], [1.0, colours["mid"]]], angle)
	return gradient([[0.0, colours["deep"]], [fade_at, colours["mid"]], [minf(fade_at * 1.9, 1.0), fade_to]], angle)

## A gradient as a style box (square: rounded and slanted shapes use backdrop's mask).
static func gradient_box(texture: Texture2D) -> StyleBoxTexture:
	var box := StyleBoxTexture.new()
	box.texture = texture
	return box

## A box cut on the slant at both ends (§7.4): tags, banners, the wipe.
static func slant_box(colour: Color, margin_h: int = 10, margin_v: int = 2) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = colour
	box.skew = Vector2(ThemeTokens.SLANT, 0.0)
	box.anti_aliasing = true
	box.content_margin_left = margin_h
	box.content_margin_right = margin_h
	box.content_margin_top = margin_v
	box.content_margin_bottom = margin_v
	return box

## Gives `box` the one large soft shadow of identity surfaces (§7.4).
static func identity_shadow(box: StyleBoxFlat) -> StyleBoxFlat:
	box.shadow_color = Color(0, 0, 0, ThemeTokens.SHADOW_ALPHA)
	box.shadow_size = ThemeTokens.SHADOW_SIZE
	box.shadow_offset = Vector2(0, ThemeTokens.SHADOW_OFFSET)
	return box

## A rounded shape (for backdrop's mask) with the card's radius.
static func rounded_box(radius: int = ThemeTokens.RADIUS_CARD) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color.WHITE
	box.set_corner_radius_all(radius)
	box.anti_aliasing = true
	return box

## A slanted tag (§7.3's Section label role): *Today*, *Kill*, *Set point*.
static func tag(text: String, fill: Color, ink: Color) -> PanelContainer:
	var made := PanelContainer.new()
	made.add_theme_stylebox_override(&"panel", slant_box(fill, 12, 1))
	made.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	made.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var words := label(text, &"section")
	paint(words, ink)
	made.add_child(words)
	return made

## The *You* tag on the human's club (§7.2, decision 97): `club.glow` with dark ink, never amber.
static func you_tag(colours: Dictionary) -> PanelContainer:
	var made := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = colours["glow"]
	box.set_corner_radius_all(3)
	box.content_margin_left = 6
	box.content_margin_right = 6
	made.add_theme_stylebox_override(&"panel", box)
	made.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	made.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	made.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var words := display_label(tr_you(), &"section", ThemeTokens.MIN_TEXT_SIZE, 16)
	paint(words, colours["on_glow"])
	made.add_child(words)
	made.tooltip_text = "Your club"
	return made

static func tr_you() -> String:
	return TranslationServer.translate("You")

## A row's highlight for the human's club (§7.2): `club.primary` at low opacity with a
## `club.glow` edge on the leading side.
static func own_row_box(colours: Dictionary) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(colours["primary"], 0.16)
	box.border_color = colours["glow"]
	box.border_width_left = 4
	box.content_margin_left = ThemeTokens.space(2)
	box.content_margin_right = ThemeTokens.space(2)
	box.content_margin_top = 1
	box.content_margin_bottom = 1
	return box

## A panel drawn with `box` (a component's own style, from tokens or club tokens).
static func styled_panel(box: StyleBox) -> PanelContainer:
	var made := PanelContainer.new()
	made.add_theme_stylebox_override(&"panel", box)
	return made

## The office rail's current destination in the club's light (frames: a club tint and a glow
## edge rather than amber, which is kept for the primary action).
static func tint_rail(buttons: Array, colours: Dictionary) -> void:
	for button: Button in buttons:
		for state in [&"pressed", &"hover_pressed"]:
			var base := button.get_theme_stylebox(state, &"ButtonRail") as StyleBoxFlat
			if base == null:
				continue
			var current := base.duplicate() as StyleBoxFlat
			current.bg_color = Color(colours["primary"], 0.14)
			current.border_color = colours["glow"]
			current.border_width_left = 4
			button.add_theme_stylebox_override(state, current)
		for item in [&"icon_pressed_color", &"icon_hover_pressed_color"]:
			button.add_theme_color_override(item, colours["glow"])

# --- U10: backdrops with the mesh and light (§7.4) ------------------------------------------

## An identity surface's backdrop, covering its parent: `fill` (a gradient) masked to `shape`
## (any style box: rounded, slanted, cut), the mesh over it unless `mesh` is null (its shader
## parameters otherwise, see IdentityLayer), and the one large soft shadow when `shadow`. The
## parent's own content goes after it. Its mesh layer is its meta "mesh".
static func backdrop(fill: Texture2D, shape: StyleBox = null, mesh: Variant = {}, shadow: bool = false) -> Control:
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if shape == null:
		shape = rounded_box(0)
	if shadow and shape is StyleBoxFlat:
		var shade := Panel.new()
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var box := identity_shadow((shape as StyleBoxFlat).duplicate() as StyleBoxFlat)
		box.bg_color = ThemeTokens.color(&"surface.sunken")
		shade.add_theme_stylebox_override(&"panel", box)
		root.add_child(shade)
	var mask := Panel.new()
	mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mask.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mask.add_theme_stylebox_override(&"panel", shape)
	mask.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	root.add_child(mask)
	var picture := TextureRect.new()
	picture.texture = fill
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_SCALE
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mask.add_child(picture)
	if mesh != null:
		var layer := IdentityLayer.new().configure(mesh)
		mask.add_child(layer)
		root.set_meta(&"mesh", layer)
	return root

## The mesh and light alone, covering its parent (no fill).
static func mesh_layer(parameters: Dictionary = {}) -> IdentityLayer:
	return IdentityLayer.new().configure(parameters)

# --- U10: motion, the office parts (§7.9) ---------------------------------------------------

## How many staggered entrances are running (screenshot tools wait for none).
static var entrances_running := 0

## Staggered entrances (§7.9): `items` enter one after another, STAGGER_STEP apart, each
## rising STAGGER_RISE px with a fade, then hold still. Under reduced motion they appear at once.
## Outside the tree (tests, tools building screens) they simply show.
static func stagger_in(items: Array) -> void:
	var index := 0
	for item: Control in items:
		if item == null or not item.visible:
			continue
		if item.has_meta(&"entrance"):
			(item.get_meta(&"entrance") as Tween).kill()
			_entered(item)
		if reduced_motion or not item.is_inside_tree():
			item.modulate.a = 1.0
			continue
		var delay := index * ThemeTokens.STAGGER_STEP
		index += 1
		item.modulate.a = 0.0
		entrances_running += 1
		var tween := item.create_tween()
		item.set_meta(&"entrance", tween)
		tween.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		tween.tween_interval(delay)
		tween.tween_method(func(t: float) -> void: _rise(item, t), 0.0, 1.0, ThemeTokens.ENTER_TIME)
		tween.finished.connect(func() -> void: UiKit._entered(item))
		if not item.has_meta(&"entrance_hooked"):
			item.set_meta(&"entrance_hooked", true)
			item.tree_exiting.connect(func() -> void: UiKit._entered(item))

## An entrance ends (finished, cut short, or its item left the tree): the item at full
## opacity where its container puts it.
static func _entered(item: Control) -> void:
	if not item.has_meta(&"entrance"):
		return
	item.remove_meta(&"entrance")
	entrances_running = maxi(entrances_running - 1, 0)
	item.modulate.a = 1.0
	if item.has_meta(&"settled"):
		item.position = item.get_meta(&"settled")
		item.remove_meta(&"settled")
	if item.get_parent() is Container:
		(item.get_parent() as Container).queue_sort()

## One step of an entrance: the fade, and the rise from where the container put the item
## (the container re-sorts it at the end, so the layout never keeps the offset).
static func _rise(item: Control, t: float) -> void:
	item.modulate.a = t
	if not item.has_meta(&"settled"):
		item.set_meta(&"settled", item.position)
	var at: Vector2 = item.get_meta(&"settled")
	item.position = at + Vector2(0, ThemeTokens.STAGGER_RISE * (1.0 - t))
