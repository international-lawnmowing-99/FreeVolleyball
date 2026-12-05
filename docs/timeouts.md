# FreeVolleyball — Timeouts: what the research says, and a model

Written 2026-11-29; the model below is what M7c built (`TimeoutEffectModel`) and decision 15 chose.

## The research

- **Lebedew & Raymond, Polish PlusLiga 2015/16** (143 of 181 matches). Sideout averaged **0.50** over the four points before a timeout and **0.67** after it. But comparable runs *without* a timeout recovered just as much. Timeouts and no timeouts were "equally effective" in the short term, with only a slight, non-significant upward tendency. Lebedew stresses that this is one league and one season, observational data (a coin-toss experiment would be needed for cause and effect), and that "no significant effect" means weak or patchy, not proven zero.

- **Lebedew, German men's league (2012):** a sideout was about **0.4 % more likely** after a timeout than at any other time, which he reads as essentially no effect. Data came from scoresheets, so how points were won isn't known.

- **Raymond, A. Lebedew & Le, beach volleyball** (1,300 matches, more than 3,700 timeouts): sideout after a timeout was no different from baseline overall. **Below World Tour level** there was evidence of an increase, particularly after losing two points.

- **Huynh et al. 2025, NCAA D-I women** (2,529 timeouts): sideout after timeouts was similar to typical play. It was higher when the timeout came **early in a run** and with the score **within 3 points**.

- **Fernández-Echeverría et al. 2019, Spanish U-14/U-16** (232 timeouts): timeouts called after **≤ 2 lost rallies** at a **2–3 point** margin "worked" most often (model-predicted 80.5 %). This compares timeouts only with each other, with no no-timeout baseline, so it says *when* timeouts look best, not whether they help.

- **Other analyses conflict.** Some NCAA blog analyses (Trinsey; evollve) found neutral or even negative effects.

## Reading it

 at elite level the true effect is near zero. Any effect that exists is small, depends on conditions (early in a run, close score) and is larger at lower levels. The apparent success of timeouts comes largely from **regression to the mean**: coaches call them after an unusual run, and sideout returns to normal anyway.

## A model for the game (M7c)

 The numbers below are design choices, not research results.

1. **The sim reproduces the illusion for free.** A team that just lost three points will usually side out next time anyway, so coaches and players will feel timeouts work even when the drawn effect is zero. That's the behaviour the research describes.

2. **Draw a hidden `timeout_effect` at new game**, e.g. from a normal distribution with mean about +0.5 percentage points of sideout and sd about 1.5 pp, clamped to −3…+5 pp. It is sometimes slightly negative and usually negligible. Store it in the save. Never show it to the player, though a stats-savvy assistant coach could hint at it.

3. **Apply it only to the next rally, scaled by conditions.**

   - Full strength when the run is ≤ 2–3 points and the margin is ≤ 3.

   - Fading to about 0 for long runs or blowouts.

   - Multiplied by a **level factor** (about 1× elite, rising to about 2–3× in amateur or youth competitions).

4. **Add small real side-effects that aren't psychological**, applied whatever the draw: a little fatigue recovery, and the chance to submit tactic changes (M7). These are mechanisms the research didn't measure.

5. **Give managers beliefs.** Each AI manager has a "timeout faith" trait (E4) that drives *when* they call timeouts, independent of the true effect. The calling patterns found in the research make good defaults: mostly at −2 to −4, more often late in the set, rarely by the serving team.

Sources: [The Truth About Timeouts](https://marklebedew.com/2016/07/07/3496) · [Timeout Studies – Loose Ends](https://marklebedew.com/2016/07/21/timeout-studies-loose-ends/) · [Timing Timeouts](https://marklebedew.com/2013/12/01/timing-timeouts) · [Timeouts In Beach Volleyball](https://marklebedew.com/2019/11/05/timeouts-in-beach-volleyball/) · [Huynh et al. 2025](https://openresearch-repository.anu.edu.au/entities/publication/1d92088a-d838-46b8-9f5d-a34310604d66) · [Fernández-Echeverría et al. 2019](https://pmc.ncbi.nlm.nih.gov/articles/PMC6844263) · [Gold Medal Squared on Trinsey](https://goldmedalsquared.com/post/when-do-volleyball-timeouts-work-best) · [evollve (NCAA)](https://evollve.substack.com/p/dont-just-do-something-stand-there)
