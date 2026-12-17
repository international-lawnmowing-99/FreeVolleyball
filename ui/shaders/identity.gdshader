// The identity layer (docs/ui-design.md §7.4, §11.1; U10, decision 97): the net's diamond mesh
// and the arena's light, drawn over an identity surface by IdentityLayer. One small shader
// instead of tiled images: the mesh is two sets of 1 px lines at ±45°, `pitch` px apart, white
// at `opacity`, faded along x by `fade`; the light is a radial glow in the club's colour and up
// to two soft beams of warm white from above. `phase` and `drift` move the light slowly for the
// title's ambient motion (the script drives them, and stops them under reduced motion).
shader_type canvas_item;

// The rect's size in base px, so the mesh's pitch is in base px whatever the rect.
uniform vec2 rect_size = vec2(100.0, 100.0);
uniform float pitch = 22.0;
uniform float opacity = 0.06;
// Along x, as fractions of the width: the mesh fades in from fade.x to fade.y and out from
// fade.z to fade.w. (0, 0, 1, 1) shows it everywhere.
uniform vec4 fade = vec4(0.0, 0.0, 1.0, 1.0);
// The mesh only between these heights (fractions), with a soft edge: a band, as the title's net.
uniform vec2 band = vec2(0.0, 1.0);
// The net's tape: a white line along the band's top, at this opacity (0: none).
uniform float tape = 0.0;
// The glow: a colour (its alpha is the strength), a centre and a radius (fractions of the width).
uniform vec4 glow_colour : source_color = vec4(0.0);
uniform vec2 glow_centre = vec2(0.7, 0.4);
uniform float glow_radius = 0.35;
// Two beams: their centres along the top (fractions of the width) and their tilts (degrees).
uniform float beam_opacity = 0.0;
uniform vec4 beam_colour : source_color = vec4(1.0, 0.97, 0.92, 1.0);
uniform vec4 beams = vec4(0.47, 18.0, 0.72, -14.0);
uniform float beam_width = 0.09;
// Ambient motion: a phase in radians and an amplitude in px.
uniform float phase = 0.0;
uniform float drift = 0.0;

float mesh_line(float along) {
	float d = abs(fract(along / (pitch * 1.41421356) + 0.5) - 0.5) * pitch;
	return clamp(1.0 - d, 0.0, 1.0);
}

float beam(vec2 p, float centre, float tilt) {
	float t = tan(radians(tilt));
	float x = centre * rect_size.x + drift * sin(phase + centre * 6.0);
	float d = abs((p.x - x) - p.y * t) * cos(radians(tilt));
	float half_width = beam_width * rect_size.x * 0.5;
	float across = 1.0 - smoothstep(0.0, half_width, d);
	float down = 1.0 - smoothstep(0.0, rect_size.y * 0.8, p.y);
	return across * down;
}

void fragment() {
	vec2 p = UV * rect_size;
	float u = UV.x;
	float fade_mask = smoothstep(fade.x, max(fade.y, fade.x + 0.0001), u) * (1.0 - smoothstep(fade.z, max(fade.w, fade.z + 0.0001), u));
	float soft = 0.04;
	float band_mask = smoothstep(band.x, band.x + soft, UV.y) * (1.0 - smoothstep(band.y - soft, band.y, UV.y));
	float mesh = max(mesh_line(p.x + p.y), mesh_line(p.x - p.y)) * opacity * fade_mask * band_mask;
	float tape_line = tape * fade_mask * (1.0 - smoothstep(0.0, 6.0, abs(p.y - band.x * rect_size.y - 6.0)));
	vec2 centre = glow_centre * rect_size + drift * vec2(sin(phase), cos(phase * 0.7));
	float glow = glow_colour.a * (1.0 - smoothstep(0.0, glow_radius * rect_size.x, length(p - centre)));
	float beams_light = beam_opacity * max(beam(p, beams.x, beams.y), beam(p, beams.z, beams.w) * 0.65);
	float white = max(mesh, tape_line);
	float total = white + glow + beams_light;
	vec3 rgb = total > 0.0 ? (vec3(1.0) * white + glow_colour.rgb * glow + beam_colour.rgb * beams_light) / total : vec3(0.0);
	float alpha = 1.0 - (1.0 - white) * (1.0 - glow) * (1.0 - beams_light);
	COLOR = vec4(rgb, alpha);
}
