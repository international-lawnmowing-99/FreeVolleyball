class_name ColourMetrics
extends RefCounted

## Colour arithmetic for club identity (U7, docs/ui-design.md §7.2, §7.12): CIE Lab and the
## CIEDE2000 difference (how far apart two colours look), WCAG contrast, HSL lightness, and
## what a colour looks like to someone with a colour-vision deficiency. Pure functions on
## `Color`, so the world generator (ClubIdentity) and the presentation (ClubTokens) share one
## definition of "too close".

## Colour-vision simulations (Machado, Oliveira and Fernandes 2009, severity 1), applied to
## linear RGB. "" is typical vision.
const VISION_MATRICES := {
	"protan": [Vector3(0.152286, 1.052583, -0.204868), Vector3(0.114503, 0.786281, 0.099216), Vector3(-0.003882, -0.048116, 1.051998)],
	"deutan": [Vector3(0.367322, 0.860646, -0.227968), Vector3(0.280085, 0.672501, 0.047413), Vector3(-0.011820, 0.042940, 0.968881)],
	"tritan": [Vector3(1.255528, -0.076749, -0.178779), Vector3(-0.078411, 0.930809, 0.147602), Vector3(0.004733, 0.691367, 0.303900)],
}

## sRGB channel to linear light.
static func linear(v: float) -> float:
	return v / 12.92 if v <= 0.04045 else pow((v + 0.055) / 1.055, 2.4)

static func _gamma(v: float) -> float:
	v = clampf(v, 0.0, 1.0)
	return v * 12.92 if v <= 0.0031308 else 1.055 * pow(v, 1.0 / 2.4) - 0.055

## WCAG 2.2 relative luminance of an opaque colour.
static func luminance(c: Color) -> float:
	return 0.2126 * linear(c.r) + 0.7152 * linear(c.g) + 0.0722 * linear(c.b)

## WCAG 2.2 contrast ratio of two opaque colours (1 to 21).
static func contrast(a: Color, b: Color) -> float:
	var la := luminance(a)
	var lb := luminance(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)

## CIE L*a*b* (D65) of an sRGB colour, as (L, a, b).
static func to_lab(c: Color) -> Vector3:
	var r := linear(c.r)
	var g := linear(c.g)
	var b := linear(c.b)
	var x := (0.4124564 * r + 0.3575761 * g + 0.1804375 * b) / 0.95047
	var y := 0.2126729 * r + 0.7151522 * g + 0.0721750 * b
	var z := (0.0193339 * r + 0.1191920 * g + 0.9503041 * b) / 1.08883
	var fx := _lab_f(x)
	var fy := _lab_f(y)
	var fz := _lab_f(z)
	return Vector3(116.0 * fy - 16.0, 500.0 * (fx - fy), 200.0 * (fy - fz))

static func _lab_f(t: float) -> float:
	return pow(t, 1.0 / 3.0) if t > 0.008856 else 7.787 * t + 16.0 / 116.0

## CIEDE2000 colour difference of two sRGB colours: about 1 is just noticeable, 20 is the
## guide's threshold for two teams' colours (§7.2).
static func delta_e(a: Color, b: Color) -> float:
	return ciede2000(to_lab(a), to_lab(b))

## CIEDE2000 of two Lab colours (Sharma, Wu and Dalal 2005).
static func ciede2000(lab1: Vector3, lab2: Vector3) -> float:
	var c1 := sqrt(lab1.y * lab1.y + lab1.z * lab1.z)
	var c2 := sqrt(lab2.y * lab2.y + lab2.z * lab2.z)
	var c_bar7 := pow((c1 + c2) / 2.0, 7.0)
	var g := 0.5 * (1.0 - sqrt(c_bar7 / (c_bar7 + 6103515625.0)))
	var a1 := (1.0 + g) * lab1.y
	var a2 := (1.0 + g) * lab2.y
	var c1p := sqrt(a1 * a1 + lab1.z * lab1.z)
	var c2p := sqrt(a2 * a2 + lab2.z * lab2.z)
	var h1p := _hue_degrees(lab1.z, a1)
	var h2p := _hue_degrees(lab2.z, a2)
	var d_l := lab2.x - lab1.x
	var d_c := c2p - c1p
	var d_h := 0.0
	if c1p * c2p != 0.0:
		d_h = h2p - h1p
		if d_h > 180.0:
			d_h -= 360.0
		elif d_h < -180.0:
			d_h += 360.0
	var d_hh := 2.0 * sqrt(c1p * c2p) * sin(deg_to_rad(d_h / 2.0))
	var l_bar := (lab1.x + lab2.x) / 2.0
	var c_bar_p := (c1p + c2p) / 2.0
	var h_bar := h1p + h2p
	if c1p * c2p != 0.0:
		if absf(h1p - h2p) <= 180.0:
			h_bar = (h1p + h2p) / 2.0
		elif h1p + h2p < 360.0:
			h_bar = (h1p + h2p + 360.0) / 2.0
		else:
			h_bar = (h1p + h2p - 360.0) / 2.0
	var t := 1.0 - 0.17 * cos(deg_to_rad(h_bar - 30.0)) + 0.24 * cos(deg_to_rad(2.0 * h_bar)) \
		+ 0.32 * cos(deg_to_rad(3.0 * h_bar + 6.0)) - 0.20 * cos(deg_to_rad(4.0 * h_bar - 63.0))
	var d_theta := 30.0 * exp(-pow((h_bar - 275.0) / 25.0, 2.0))
	var c_bar_p7 := pow(c_bar_p, 7.0)
	var r_c := 2.0 * sqrt(c_bar_p7 / (c_bar_p7 + 6103515625.0))
	var l50 := (l_bar - 50.0) * (l_bar - 50.0)
	var s_l := 1.0 + 0.015 * l50 / sqrt(20.0 + l50)
	var s_c := 1.0 + 0.045 * c_bar_p
	var s_h := 1.0 + 0.015 * c_bar_p * t
	var r_t := -sin(deg_to_rad(2.0 * d_theta)) * r_c
	var tl := d_l / s_l
	var tc := d_c / s_c
	var th := d_hh / s_h
	return sqrt(tl * tl + tc * tc + th * th + r_t * tc * th)

static func _hue_degrees(b: float, a: float) -> float:
	if a == 0.0 and b == 0.0:
		return 0.0
	return fposmod(rad_to_deg(atan2(b, a)), 360.0)

## What `c` looks like to someone with the colour-vision deficiency `mode` ("protan",
## "deutan", "tritan"; anything else returns `c`).
static func simulate_vision(c: Color, mode: String) -> Color:
	if not VISION_MATRICES.has(mode):
		return c
	var rows: Array = VISION_MATRICES[mode]
	var v := Vector3(linear(c.r), linear(c.g), linear(c.b))
	return Color(_gamma((rows[0] as Vector3).dot(v)), _gamma((rows[1] as Vector3).dot(v)), _gamma((rows[2] as Vector3).dot(v)), c.a)

## CIEDE2000 between `a` and `b` as someone with `mode` sees them ("" for typical vision).
static func delta_e_seen(a: Color, b: Color, mode: String = "") -> float:
	return delta_e(simulate_vision(a, mode), simulate_vision(b, mode))

## HSL (hue 0..1, saturation, lightness) of `c`.
static func to_hsl(c: Color) -> Vector3:
	var hi := maxf(c.r, maxf(c.g, c.b))
	var lo := minf(c.r, minf(c.g, c.b))
	var l := (hi + lo) / 2.0
	if hi == lo:
		return Vector3(0.0, 0.0, l)
	var d := hi - lo
	var s := d / (2.0 - hi - lo) if l > 0.5 else d / (hi + lo)
	return Vector3(c.h, s, l)

## The colour with HSL (`h` 0..1, `s`, `l`).
static func from_hsl(h: float, s: float, l: float, alpha: float = 1.0) -> Color:
	s = clampf(s, 0.0, 1.0)
	l = clampf(l, 0.0, 1.0)
	if s == 0.0:
		return Color(l, l, l, alpha)
	var q := l * (1.0 + s) if l < 0.5 else l + s - l * s
	var p := 2.0 * l - q
	return Color(_hue_channel(p, q, h + 1.0 / 3.0), _hue_channel(p, q, h), _hue_channel(p, q, h - 1.0 / 3.0), alpha)

static func _hue_channel(p: float, q: float, t: float) -> float:
	t = fposmod(t, 1.0)
	if t < 1.0 / 6.0:
		return p + (q - p) * 6.0 * t
	if t < 0.5:
		return q
	if t < 2.0 / 3.0:
		return p + (q - p) * (2.0 / 3.0 - t) * 6.0
	return p

## `c` with its HSL lightness set to `l` (hue and saturation kept).
static func with_lightness(c: Color, l: float) -> Color:
	var hsl := to_hsl(c)
	return from_hsl(hsl.x, hsl.y, l, c.a)

## `c` made lighter (HSL lightness, in steps) until its contrast with `against` is at least
## `ratio`; white if nothing short of it is enough.
static func lightened_to_contrast(c: Color, against: Color, ratio: float) -> Color:
	var hsl := to_hsl(c)
	var l := hsl.z
	while l < 1.0:
		var candidate := from_hsl(hsl.x, hsl.y, l, c.a)
		if contrast(candidate, against) >= ratio:
			return candidate
		l += 0.02
	return Color(1, 1, 1, c.a)

## Of `candidates`, the one with the highest contrast against `background` (the first if
## several tie).
static func best_contrast(background: Color, candidates: Array) -> Color:
	var best: Color = candidates[0]
	for candidate in candidates:
		if contrast(candidate, background) > contrast(best, background):
			best = candidate
	return best
