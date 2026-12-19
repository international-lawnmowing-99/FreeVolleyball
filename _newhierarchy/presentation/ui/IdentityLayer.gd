class_name IdentityLayer
extends ColorRect

## The mesh and the arena light over an identity surface (U10, docs/ui-design.md §7.4, §11.1):
## a rect drawn by `res://ui/shaders/identity.gdshader`, covering its parent and ignoring the
## mouse. Set its look with `configure` (the shader's parameters by name); `ambient` drifts the
## light slowly (§7.9: the title, moments, the match's idle frames; never office screens),
## stopped under reduced motion and while the window is out of focus. Only identity surfaces
## carry one, never under text smaller than the Title role.

const SHADER := preload("res://ui/shaders/identity.gdshader")
## One ambient loop, in seconds (§7.9: 6 to 12 s), and its drift in px (under 10).
const AMBIENT_LOOP := 10.0
const AMBIENT_DRIFT := 8.0

## Whether the light drifts (the title screen's ambient motion).
var ambient := false:
	set(on):
		ambient = on
		set_process(on)
var _phase := 0.0

func _init() -> void:
	color = Color(1, 1, 1, 1)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shading := ShaderMaterial.new()
	shading.shader = SHADER
	material = shading
	shading.set_shader_parameter(&"pitch", ThemeTokens.MESH_PITCH)
	shading.set_shader_parameter(&"opacity", ThemeTokens.MESH_OPACITY)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(_sized)
	set_process(false)

## Sets shader parameters by name (pitch, opacity, fade, band, tape, glow_colour, glow_centre,
## glow_radius, beam_opacity, beams, beam_width). Returns itself, to chain.
func configure(parameters: Dictionary) -> IdentityLayer:
	for key in parameters:
		(material as ShaderMaterial).set_shader_parameter(StringName(key), parameters[key])
	return self

func parameter(name: StringName) -> Variant:
	return (material as ShaderMaterial).get_shader_parameter(name)

func _sized() -> void:
	(material as ShaderMaterial).set_shader_parameter(&"rect_size", size)

## Whether the ambient motion runs now: on, motion not reduced, and the window in focus.
func moving() -> bool:
	if not ambient or UiKit.reduced_motion or not is_inside_tree():
		return false
	return get_window().has_focus()

func _process(delta: float) -> void:
	var shading := material as ShaderMaterial
	if UiKit.reduced_motion:
		shading.set_shader_parameter(&"drift", 0.0)
		return
	if not moving():
		return  # paused where it is while the window is out of focus
	_phase = fmod(_phase + delta * TAU / AMBIENT_LOOP, TAU)
	shading.set_shader_parameter(&"phase", _phase)
	shading.set_shader_parameter(&"drift", AMBIENT_DRIFT)
