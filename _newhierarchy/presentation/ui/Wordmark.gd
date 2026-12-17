class_name Wordmark
extends VBoxContainer

## The game's wordmark (U10, docs/ui-design.md §7.11): *Free* in Saira SemiBold capitals with
## wide letter spacing after the amber slash, over *Volleyball* in Display XL; or, where the
## full wordmark doesn't fit (the rail's top), the slash and *FV*. Set in the font, never as an
## image; the slash is the accent at the slant's angle, the game's own mark (§7.2).

## The full wordmark's Display XL size at scale 1 (the title screen, §6.1).
const FULL_SIZE := 124
const COMPACT_SIZE := 30

var compact := false
## The slash, the small word and the big word (the compact mark has no small word).
var slash: Panel
var small_word: Label
var big_word: Label

## The wordmark at `scale` of the title screen's size, or the compact mark.
static func make(scale: float = 1.0, is_compact: bool = false) -> Wordmark:
	var mark := Wordmark.new()
	mark.build(scale, is_compact)
	return mark

func build(scale: float, is_compact: bool) -> void:
	compact = is_compact
	for child in get_children():
		child.free()
	accessibility_name = "FreeVolleyball"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override(&"separation", 0)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.alignment = BoxContainer.ALIGNMENT_CENTER if compact else BoxContainer.ALIGNMENT_BEGIN
	top.add_theme_constant_override(&"separation", roundi((4 if compact else 14) * scale))
	add_child(top)
	slash = Panel.new()
	slash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slash.custom_minimum_size = Vector2(18, 8) * scale if compact else Vector2(54, 12) * scale
	slash.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bar := StyleBoxFlat.new()
	bar.bg_color = ThemeTokens.color(&"accent")
	# The slash leans further than a tag: twice the slant, as the frames draw it.
	bar.skew = Vector2(ThemeTokens.SLANT * 2.0, 0.0)
	bar.anti_aliasing = true
	slash.add_theme_stylebox_override(&"panel", bar)
	top.add_child(slash)
	if compact:
		big_word = _word("FV", 800, roundi(COMPACT_SIZE * scale), 0.0, true, &"text.primary")
		top.add_child(big_word)
		small_word = null
		return
	var small_size := roundi(34 * scale)
	small_word = _word("Free", 600, small_size, 0.42 * small_size, false, &"text.secondary")
	top.add_child(small_word)
	big_word = _word("Volleyball", 800, roundi(FULL_SIZE * scale), 0.005 * FULL_SIZE * scale, true, &"text.primary")
	add_child(big_word)

func _word(text: String, weight: int, size: int, tracking: float, italic: bool, tone: StringName) -> Label:
	var word := UiKit.label(text, &"display_xl" if italic else &"section", tone)
	word.uppercase = true
	word.mouse_filter = Control.MOUSE_FILTER_IGNORE
	word.add_theme_font_override(&"font", ThemeBuilder.saira(weight, size, roundi(size * (0.9 if italic else 1.18)), tracking, italic))
	word.add_theme_font_size_override(&"font_size", size)
	UiKit.set_tone(word, tone, &"")
	return word
