# Injuries and brittleness: the model and its numbers (A3, A3b)

Designed 2026-12-09 from decisions 72 and 74. **Built 2026-12-12 (A3)** in `InjuryModel` and `Injuries`,
and the rolls during a match (A3b, the same day) in `MatchInjuries`. The rates and severities come from
studies; the other numbers are design choices, marked as such. All are for P3 to tune.

## What the research says

| Finding | Source |
| - | - |
| Match play, senior internationals: 4.8 injuries causing time off per 1,000 player hours (men 5.1, women 4.5; not a significant difference). Juniors: 2.4. | FIVB, 2015 |
| Of the 143 injuries with a known absence of a day or more: 1–2 days 54 %, 3–7 days 22 %, 8–28 days 17 %, over 4 weeks 5 %, 6 months or more 2 % | FIVB, 2015 |
| Training: cohorts report about 1–2 injuries per 1,000 hours | cited in FIVB, 2015 |
| Dutch second and third divisions, training and matches: 2.6 per 1,000 hours | Verhagen, 2004 |
| A German men's professional team over six seasons: 2.58 injuries a player, most of them minor, 4.4 per 1,000 hours, and 17 days lost per player per season | 2015 |
| Elite football: 2.7 times the risk after an injury the season before, about 1.2 times per earlier injury. Over 31s 1.2 times, not significant: age alone is a weak factor. | Hägglund, 2006 |
| Professional football, 4 days or fewer between matches against 6 or more: 1.09 times the injuries, 1.32 times the muscle injuries | Bengtsson, 2013 |
| Achilles ruptures in professional sport: 76 % return, after 11 months on average, often below their old level | review, 2021 |
| College volleyball after a knee ligament (ACL) injury: 93 % return, at their old level | 2024 |

## Brittleness

A 0–100 stat every manager sees. **50 is average, and the injury chance is proportional to it:** 25
means half the chance per point, 100 twice.

- **At 17:** normal, mean 48, spread 10, kept within 20–80.
- **Age (permanent), each year end:** `gain(age) × ageing rate`
  - `gain` is 0 before 24, 0.5 a year from 24 to 29, then `0.5 + 0.25 × (age − 29)`.
  - That is +3 by 30, +9 by 35 and +16 by 38, so a 35-year-old has about 1.2 times the risk.
  - The ageing rate is the athlete's own, drawn once (log-normal around 1, spread 0.35), fixed for life
    and **hidden**. The manager sees only what it did to the stat.
- **Major injuries (permanent), on return:** +6 after 29–179 days out, +12 after 180 or more.
- **Never above 100.**
- **Fatigue (temporary):** `effective = brittleness × (1 + 0.5 × week + 0.25 × match)`
  - `week` (0–1) is how far the last days' load is above the athlete's usual: `clamp(load / usual − 1, 0, 1)`.
    A match adds the share of its points they played, a session 0.2, and the load fades by `e^(−days/7)`.
    The usual load is 1 (five sessions) + their usual share of a match. Two matches in a week settle
    at 1.20 times the risk, and three at 1.35.
  - `match` (0–1) is tiredness in this match: `clamp((1 − jump capacity) / 0.15, 0, 1)`, from
    `JumpDecayModel`.
  - The screen shows both numbers, such as "Brittleness 52 (62 now: tired)".

**Year-end summary.** When stats are adjusted, the manager gets one message listing each player's
changes with the reason where there is one: "Rossi, 33: jump −1 cm, speed −0.1, brittleness 58 → 65
(age +1, knee injury +6)". An injury's own losses are also reported when the player returns.

## The roll

Before each point for each athlete on court, and before each session for each athlete training:

```
chance = base × effective / 50        base = 0.000044 a point, 0.004 a session (2 hours)
roll   = rng.randf()
injured if roll < chance
depth  = 1 − roll / chance            how far under, 0 to 1
```

The depth sets the days out, along this curve (interpolated on the logarithm of the days):

| Depth | 0 | 0.54 | 0.76 | 0.93 | 0.979 | 1 |
| - | - | - | - | - | - | - |
| Days out | 1 | 3 | 8 | 29 | 180 | 365 |

- **Why a curve:** the depth is evenly spread, so a straight line would make half of all injuries last
  six months.
- **Why a share and not the plain difference:** with the plain difference, a sturdy player could never
  get a bad injury. Brittle players are hurt more often, not worse.

**Lasting damage**, for major injuries only (design choice): the athlete loses a share of jump, speed
and stamina, each rolled separately.

| Days out | Lost |
| - | - |
| 29–179 | 0–2 % |
| 180 or more | 2–8 % |
| 180 or more, one in ten (the Froome case) | 10–20 % |

**Leagues without a human** use the quick model, which has no players per point. They roll once a match
per athlete with `1 − (1 − chance)^points played`, and once a week for training. The severity curve is
the same, so the rates match.

## What it gives

Simulated outside the game: 6,000 squads of 14 over a 34-match season with about 220 sessions, and
6,000 starters' careers from 18 to 35. The in-match tiredness was held at a typical 0.25.

| | Model | Research |
| - | - | - |
| Injuries causing time off, per squad per season | 13.7 (usually 9–19) | — |
| of those: 1–2 days / 3–7 / 8–28 / 29–179 / 180 or more | 7.4 / 3.0 / 2.4 / 0.7 / 0.3 | the FIVB split |
| Days lost per player per season | 12 | 17 (one team, overuse included) |
| Matches, per 1,000 hours | 4.5 | 4.8 |
| Training, per 1,000 hours | 1.95 | about 1–2 |
| A starter's injuries a season at brittleness 25 / 50 / 75 / 100 | 0.6 / 1.1 / 1.6 / 2.1 | — |
| Major injuries in a starter's career | 1.6 (25 % have none, 22 % three or more) | — |

About 88 % of injuries happen in training, because players spend far more hours there (440 a season against about 25 in matches). Until A2
brings training, A3 can roll once for each assumed session (five a week).

## As built (A3)

- Sessions are Monday to Friday, none on the club's match days and none in June and July (216 a season).
  A match adds load to the six only, a whole match each, until per-point shares are kept.
- An injured player is out from the day of the session and back at the start of the last day counted.
  A club keeps six available: an injury that would leave fewer is played through until others are back.
- Measured over 400 squads (training only): 11.9 injuries a squad, split 6.53 / 2.59 / 1.93 / 0.62 / 0.27,
  12.3 days lost a player. Two matches a week settle at 1.19 times the risk and three at 1.39.

## As built (A3b)

- After each rally, one roll for each athlete who was on court, on the match's own generator (a match
  nobody is hurt in is unchanged). The chance is the point's (brittleness, −1 counting as 50, and this
  match's tiredness; not yet the recent load, A3b.1) times a weight from the rally: an average point's
  chance is 35 % net landings (a spike within 2 m of the net, or a block), 25 % dives (a pass at half
  the lunge or more) and 40 % the rest, each divided by its mean (0.126 and 0.054 a player a point).
- 3 days out or more stops the rally, which is replayed (17.1.1); he goes off through M7d's chain with no
  3-minute recovery, down to an incomplete team. A 1–2 day knock is played through.
- The quick model rolls once a match for each of the six, `1 − (1 − p)^points`, with tiredness 0.25.
- Measured: 4.45 per 1,000 player hours on court at brittleness 50; with the quick model's match rolls
  a squad's season comes to 13.6 injuries (11.9 training, 1.8 matches).

## As built (A3.1): niggles

- An injury of 1–2 days (a session's, or a match's knock played through) to a player without a niggle
  is a niggle instead: he stays available for 3 days per day out. In matches he plays at 6 % less jump
  (the reaches lose the same) and 5 % less speed, on the match's copies only (MatchConditionTracker's
  fresh ratings; a copy in the quick model), and his effective brittleness is 1.5 times higher (sessions,
  points, the quick model's match roll, the squad tab). Each match he plays on in adds 2 days.
- A further 1–2 day injury while niggled escalates it: he is out for the knock's days or the rest of
  the niggle, whichever is longer. A worse injury takes over from it.
- An AI club rests a niggled starter when its best six without him is weaker by at most 10 % of his
  overall; a human manager rests him by leaving him out. In a detailed match, a niggled player's knock
  marks his niggle as worse, and an AI coach leaves him out of the next set for the bench player who
  fits his role best.
- All first guesses (InjuryModel's NIGGLE_ constants). The injury table still counts niggles as the
  1–2 day injuries they came from.

## When A3 was planned

- **Test:** over seeded seasons, injuries per squad, the severity split and days lost stay within 20 %
  of the table.
- **Saves:** brittleness, the hidden ageing rate, the current injury and the recent load are saved with
  the athlete; older saves draw them from a seed of the athlete's id.
- **Retirement:** P3 should check that brittle veterans retire at a sensible age.

## Sources

- [FIVB Injury Surveillance System, 4-year data](https://www.fivb.com/wp-content/uploads/2024/03/BJS_ISS_FIVB_2015.pdf) (Bere and others, 2015; tables 1 and 2)
- [German professional team, 6 seasons](https://pubmed.ncbi.nlm.nih.gov/26410124/) (2015; abstract only)
- [Dutch one-season cohort](https://doi.org/10.1136/bjsm.2003.005785) (Verhagen and others, 2004; abstract only)
- [Previous injury as a risk factor in elite football](https://www.diva-portal.org/smash/get/diva2:23277/FULLTEXT01.pdf) (Hägglund and others, 2006)
- [Fixture congestion in professional football](https://www.diva-portal.org/smash/get/diva2:647838/FULLTEXT01.pdf) (Bengtsson and others, 2013; from a search summary)
- [Achilles ruptures in professional athletes, a review](https://doi.org/10.1177/1071100720969633) (2021; abstract only)
- [ACL injuries in Division I volleyball](https://www.tandfonline.com/doi/full/10.1080/00913847.2024.2351790) (2024; from a search summary)
