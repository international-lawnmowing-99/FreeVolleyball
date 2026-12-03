class_name Glicko2
extends RefCounted

## Glicko-2 ratings (N8), as in Mark Glickman's "Example of the Glicko-2 system": a rating,
## a rating deviation (how unsure the rating is) and a volatility per player, updated once
## per rating period from that period's results. Players who don't play in a period only
## grow more uncertain (`idle()`).

const DEFAULT_RATING := 1500.0
const DEFAULT_DEVIATION := 350.0
const DEFAULT_VOLATILITY := 0.06
## How much volatility may change between periods (Glickman suggests 0.3–1.2).
const TAU := 0.5
const SCALE := 173.7178
const EPSILON := 0.000001

static func new_player() -> Dictionary:
	return {"rating": DEFAULT_RATING, "deviation": DEFAULT_DEVIATION, "volatility": DEFAULT_VOLATILITY}

## The player's new {"rating", "deviation", "volatility"} after one period's games:
## `games` is [{"rating", "deviation", "score"}] with score 1 for a win, 0 for a loss.
static func update(player: Dictionary, games: Array) -> Dictionary:
	if games.is_empty():
		return idle(player)
	var mu := (float(player["rating"]) - DEFAULT_RATING) / SCALE
	var phi := float(player["deviation"]) / SCALE
	var sigma := float(player["volatility"])
	var v_inverse := 0.0
	var delta_sum := 0.0
	for game in games:
		var mu_j := (float(game["rating"]) - DEFAULT_RATING) / SCALE
		var phi_j := float(game["deviation"]) / SCALE
		var g := _g(phi_j)
		var e := _e(mu, mu_j, phi_j)
		v_inverse += g * g * e * (1.0 - e)
		delta_sum += g * (float(game["score"]) - e)
	var v := 1.0 / v_inverse
	var delta := v * delta_sum
	var new_sigma := _volatility(phi, sigma, v, delta)
	var phi_star := sqrt(phi * phi + new_sigma * new_sigma)
	var new_phi := 1.0 / sqrt(1.0 / (phi_star * phi_star) + 1.0 / v)
	var new_mu := mu + new_phi * new_phi * delta_sum
	return {"rating": new_mu * SCALE + DEFAULT_RATING, "deviation": new_phi * SCALE, "volatility": new_sigma}

## A period without games: the rating stays, the deviation grows.
static func idle(player: Dictionary) -> Dictionary:
	var phi := float(player["deviation"]) / SCALE
	var sigma := float(player["volatility"])
	return {"rating": float(player["rating"]), "deviation": minf(sqrt(phi * phi + sigma * sigma) * SCALE, DEFAULT_DEVIATION),
		"volatility": sigma}

## The chance that `a` beats `b`.
static func expected(a: Dictionary, b: Dictionary) -> float:
	var mu := (float(a["rating"]) - DEFAULT_RATING) / SCALE
	var mu_j := (float(b["rating"]) - DEFAULT_RATING) / SCALE
	var phi := sqrt(pow(float(a["deviation"]) / SCALE, 2.0) + pow(float(b["deviation"]) / SCALE, 2.0))
	return _e(mu, mu_j, phi)

static func _g(phi: float) -> float:
	return 1.0 / sqrt(1.0 + 3.0 * phi * phi / (PI * PI))

static func _e(mu: float, mu_j: float, phi_j: float) -> float:
	return 1.0 / (1.0 + exp(-_g(phi_j) * (mu - mu_j)))

## Step 5 of the paper: the new volatility, by the Illinois algorithm.
static func _volatility(phi: float, sigma: float, v: float, delta: float) -> float:
	var a := log(sigma * sigma)
	var f := func(x: float) -> float:
		var ex := exp(x)
		return ex * (delta * delta - phi * phi - v - ex) / (2.0 * pow(phi * phi + v + ex, 2.0)) - (x - a) / (TAU * TAU)
	var big_a := a
	var big_b: float
	if delta * delta > phi * phi + v:
		big_b = log(delta * delta - phi * phi - v)
	else:
		var k := 1
		while float(f.call(a - k * TAU)) < 0.0:
			k += 1
		big_b = a - k * TAU
	var f_a: float = f.call(big_a)
	var f_b: float = f.call(big_b)
	var guard := 0
	while absf(big_b - big_a) > EPSILON and guard < 100:
		var big_c := big_a + (big_a - big_b) * f_a / (f_b - f_a)
		var f_c: float = f.call(big_c)
		if f_c * f_b <= 0.0:
			big_a = big_b
			f_a = f_b
		else:
			f_a = f_a / 2.0
		big_b = big_c
		f_b = f_c
		guard += 1
	return exp(big_a / 2.0)
