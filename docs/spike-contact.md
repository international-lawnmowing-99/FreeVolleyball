# Where a spiker meets the ball

How the rally sim decides how far from the net an attacker contacts the ball, and why.
The code is `_newhierarchy/simulation/physics/SpikeJump.gd` (the formulas). Two other files
use it: `SetPlayAnalysis._attack_contact_position` (the planned contact) and
`SetAttempt.choose_contact` (adjusting to the set that actually arrives). Keep this document
and those files in step.

## Why the old numbers were wrong

- **Before this change**, front-row contact came from a fixed role table: 0.9–1.3 m from the
  net, the same for every hitter. Back-row contact was 5.5–5.9 m, which is too far: real
  back-row attacks are hit around 2–3 m from the net.
- **Legacy `Athlete.CreateSpikes`** used `spike_height / 2 + 0.15` for the front row, about
  1.75 m. That ties distance to reach, which isn't the physical reason. It began as a
  half-the-vertical-jump simplification and was never derived.
- **After an imperfect set**, the attack contact became wherever the ball happened to pass the
  planned height. The hitter never adjusted.

## The biomechanics, step by step

1. **Approach.** The hitter runs 2–4 steps and reaches about 3.5–4.5 m/s horizontally (elite
   men) on the last, longest step.
2. **Penultimate and plant (braking).** The last two steps plant ahead of the centre of mass.
   Knees and hips flex and the plant leg brakes, turning much of the horizontal speed into
   vertical speed. The non-hitting-side leg does much of this braking. How hard the hitter
   brakes sets the split between height and forward travel.
3. **Takeoff.** Vertical speed is `vz = sqrt(2 g J)`, where `J` is the centre-of-mass rise
   (`vertical_jump`). For J = 0.6–1.0 m, vz is about 3.4–4.4 m/s. Whatever horizontal speed
   `vx` remains carries the body forward through the whole flight. Gravity doesn't act
   horizontally, and air resistance on the body is negligible over 0.8 s.
4. **Flight to the apex.** Time to the top is `t = vz / g`, about 0.35–0.45 s. In that time the
   body moves forward `drift = vx · t`.
5. **Contact.** The hitter wants the ball at maximum height, so contact is at the apex, with the
   hitting arm fully extended up and slightly forward. The hand is about 0.12 × standing
   height ahead of the centre of mass, roughly 0.2–0.25 m.
6. **Descent and landing.** The body keeps moving forward by the same `drift` on the way down.
   At landing the knees and chest are about 0.13 × height (roughly 0.25 m) ahead of the centre
   of mass. They must not touch the net between the antennae: a net touch is a fault. Feet may
   reach the centre line, so the net is the binding limit, not the line.
7. **Momentum into the ball (secondary).** Forward speed at contact adds a little to the hand's
   speed and so to the ball. The model adds `0.5 × vx` to spike speed. This is why hitters
   don't simply jump straight up.

## How much energy goes forward

Write the horizontal share of the takeoff kinetic energy as `s = vx² / (vx² + vz²)`. Then:

- `vx = vz · sqrt(s / (1 − s))`
- `drift = vx · vz / g = 2 J · sqrt(s / (1 − s))`

The share depends only on technique. The jump height scales the result.

| Situation | Share `s` | vx (J = 0.9 m) | Drift to apex |
|---|---|---|---|
| Straight-up jump for a tight set, block jump | 0–5 % | 0–1.0 m/s | 0–0.41 m |
| Typical front-row spike | 10–20 % (model 15 %) | 1.4–2.1 m/s | 0.60–0.90 m (0.76 m) |
| Back-row (pipe, D) attack | 15–30 % (model 20 %) | 1.7–2.8 m/s | 0.76–1.18 m (0.90 m) |
| Broad jump forward, upper limit | 35 % | 3.1 m/s | 1.32 m |

These ranges are estimates, not measurements. They are consistent with published spike-jump
kinematics, where takeoff vertical speed is about 2.6–2.8 m/s in sub-elite samples and higher
in elite, back-row attacks take off with more speed, and one-foot (slide) jumps keep more
horizontal speed than two-foot jumps. They are also consistent with landings typically
0.5–1.5 m in front of takeoff. M10b calibration may adjust the defaults.

## The formulas

With `h` = standing height and `J` = `vertical_jump`:

- **Front row, closest safe contact for share s:**
  `d_front(s) = drift(J, s) + 0.13 h + 0.05 − 0.12 h`
  This is the drift, plus how far the body reaches ahead of the centre of mass at landing,
  plus a 5 cm margin, minus how far the hand reaches ahead at contact.
- **Front row, ideal contact:** `d_front(0.15)`, about 0.8 m for J = 0.9 m and h = 1.75 m.
- **Front row, minimum:** `d_front(0) ≈ 0.07 m`. The hitter jumps straight up, losing the
  momentum bonus. This is how a tight set is still attacked.
- **Back row:** the takeoff must be behind the 3 m line. The model takes off 0.3 m behind it,
  so the ideal is `d_back = 3.0 + 0.3 − drift(J, 0.20) − 0.12 h`, about 2.2 m. The minimum
  uses the maximum broad jump from right on the line:
  `3.0 − drift(J, 0.35) − 0.12 h`, about 1.5 m.

Legacy used `3.1 − J / 2` for the back row, about 2.65 m, which is close to this. Using `J`
rather than `spike_height` for the front row matches the physics above, because the drift
scales with `J`.

## Adjusting to the set

The hitter starts towards the planned contact. When the set leaves the setter's hands, the
hitter reads its actual path and picks where to meet it (`SetAttempt.choose_contact`):

1. **Sample the set's path** every 0.02 s from its apex down to 1.5 m.
2. **Keep a point only if** the ball is descending, the hand can reach it (`spike_height`), and
   it is no closer to the net than the minimum contact distance. A back-row hitter must also
   meet the ball where a takeoff behind the 3 m line can reach.
3. **Score each point.** Height lost below `spike_height` costs the most. Distance from the
   ideal contact costs less. Running further than the hitter can before jumping costs more:
   speed × (time to that point − 0.3 s reaction − time to the apex).
4. **The cheapest point becomes the contact.** For a front-row hitter, the horizontal share the
   gap to the net allows (up to 35 %) sets the momentum bonus. A back-row hitter keeps the 20 %
   default. If no point on our side is usable and the set carries over the net, it becomes a
   free ball for the other team (`imperfect_over_net`). A set with no legal point on our side
   is met at the safest reachable point; attacking from there is M3's off-system play.

A perfect set needs no adjustment: the contact is the planned one.

## Related: how hard the ball comes down

How far off the net a hard spike can be hit and still land in also depends on how fast the
ball drops. Topspin, plus drag that the flight doesn't integrate, brings a spike down much
faster than gravity alone. `AttackAttempt.SPIKE_GRAVITY_SCALE` is 2.0 (legacy used 3.0). At
1.3, a hard ball from 0.8 m off the net could only clear the tape by going long.

## What isn't modelled

- Arm swing and body rotation timing.
- Approach angle: legacy allowed about 45° off perpendicular to the net, and here the
  sideways shift is just a running distance.
- One-foot versus two-foot takeoffs.
- Drift along the net.
- Per-athlete technique. The share is the same for everyone until F4 adds an athlete model
  that can hold it.

## Sources

The kinematic ranges were checked against these spike-jump studies (indicative; small samples):

- [Takeoff kinematics of front-row and back-row spikes (ISBS proceedings)](https://ojs.ub.uni-konstanz.de/cpa/article/view/2606/2454)
- [Approach speed and take-off in volleyball spike jumps (ISBS proceedings)](https://ojs.ub.uni-konstanz.de/cpa/article/view/2990/2835)
- [Influence of the step number of the approach run on spike-jump kinematics](https://oasis.library.unlv.edu/scholarship_kin/vol4/iss1/15/)
- [Role of the non-attacking leg in the spike jump (PMC)](https://pmc.ncbi.nlm.nih.gov/articles/PMC12751981/)
