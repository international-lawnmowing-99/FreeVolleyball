# Nation data: GDP, volleyball culture and Great Britain (W1.1)

`Data/nations.json` gets its `iso`, `gdp_per_capita` and `volleyball_culture` from
`tools/nation_data/nation_inputs.csv` (the raw figures, one row a nation) through
`tools/nation_data/build_nations.py` (the formula). To change a figure or a weight, edit one of
those and run the script. Collected 2026-12-08.

## GDP per capita

Purchasing power parity, current international dollars, the latest year each source has:

| Nations | Source |
| - | - |
| Most (2025 or 2024; San Marino 2023, Syria and the US Virgin Islands 2022) | World Bank, `NY.GDP.PCAP.PP.CD` |
| Chinese Taipei, Venezuela, Yemen, South Sudan | IMF, October 2026 estimates, through Wikipedia's list |
| Cuba, DPR Korea, Eritrea, Monaco, Liechtenstein and small territories | CIA World Factbook, through Wikipedia's list (some old: Gibraltar 2014, Guam and American Samoa 2016) |
| England, Scotland, Wales, Northern Ireland | The UK's World Bank figure × each one's 2024 GDP per head against the UK's (ONS: £42,171, £39,441, £31,484, £35,108 against £41,627) |
| Vatican | Italy's figure |
| Antarctica, Penguins | None: the loader's neutral 10,000 |

## Volleyball culture

```
culture    = min(1, 0.1 + score)
results    = (0.55 × ranking + 0.20 × Olympics + 0.10 × World Championships) / 0.85
score      = results                               where engagement is unknown
           = 0.85 × results + 0.15 × engagement    where it is known
```

- **Each results part** is worked out for men and for women, then joined as 0.6 × the better + 0.4 ×
  the other, because culture is one number and a nation strong in one game still has a volleyball
  culture.
- **Ranking:** FIVB world-ranking points ÷ the top team's (men 15 October 2026, women 2 October
  2026). Unranked teams get 0.
- **Olympics, 2000–2024 (7):** 1st 1.0, 2nd 0.85, 3rd 0.75, 4th 0.65, 5th–8th 0.5, any other
  qualifier 0.3; summed ÷ 7.
- **World Championships, 2002–2025 (7):** 1st 1.0, 2nd 0.8, 3rd 0.65, 4th 0.5; summed ÷ 7.
- **Engagement:** the mean of whichever of these is known, each capped at 1: registered players per
  1,000 people ÷ 8; share of people who follow volleyball ÷ 0.75; average league crowd ÷ 3,000;
  1 for the nation's favourite sport, 0.85 for its second.
- Serbia takes Yugoslavia's and Serbia and Montenegro's results since 2000. Great Britain has no
  ranking, so it takes its home nations' mean by population.

The weights are first guesses, for P3 to tune. The highest are Italy 0.92, Brazil 0.89, Poland 0.83,
USA 0.78, Russia 0.77, Japan 0.70, Serbia 0.63 and Turkey 0.62. The mean is 0.20, and 72 nations sit
on the floor of 0.1.

**Weak spots.**

- **Engagement covers nine nations**, because no source compares player numbers or fans across
  countries: Italy (322,349 players, 2017–18; crowds of about 3,000), Germany (464,148 members,
  2025), France (220,360 licences, 2025), Poland (crowds of 2,515, 2024–25), Brazil (50 % fans,
  2022), USA (27 % fans), the Philippines (73 %, measure not defined; second sport), Thailand and
  Vietnam (second sport). The measures differ, which is why the weight is small.
- **Ranking points leave out many small federations**, which play few ranked matches.
- **Results already reflect population,** and `TalentPoolModel` counts population again. So small,
  strong nations (Slovenia, Serbia) still come out weaker than in life, and India and Indonesia
  stronger.
- **One number serves both genders.** The Dominican Republic, Kenya and Thailand are much stronger
  in the women's game.

**Effect.** Mean overall of the national squads in a default world (seed 91), strongest first:

- Before: India, Pakistan, China, Indonesia, USA, Nigeria, Brazil, France, Ethiopia, Bangladesh
- After: Brazil, USA, Italy, China, Poland, Russia, Japan, India, France, Turkey

## Great Britain and the home nations

England, Scotland, Wales and Northern Ireland are separate members of the international bodies and
are ranked separately. Great Britain is not an FIVB member.

| Competition | Who plays |
| - | - |
| Olympic Games | Great Britain. Indoors, if any home nation qualifies, Team GB has qualified, and the British Volleyball Federation picks the team. |
| World and European Championships and their qualifiers, age-group championships, regional events (NEVZA, Five Nations, Nordic Cup) | Each home nation |
| World ranking | Each home nation (men: Scotland 60th, Northern Ireland 85th, England 135th; Wales unranked) |
| Commonwealth Games | Each home nation; that is how those Games work, and they have had only beach volleyball |
| European Games, World University Games | Great Britain: an inference (they are entered by Olympic committees and British university sport), not checked |

An exception in the past: from 2006 to 2012 the FIVB let Great Britain play ordinary competitions
(the European League, World and European Championship qualifiers) to prepare for London 2012, where
it played as host.

In the game (W1.3, decision 68) Great Britain plays the Olympics only, for any home nation that
qualifies, with a squad from all four nations' players; it has no clubs, players or ranking of its
own. The home nations play everything else, the European Games included (the inference above aside).

## Sources

- [World Bank, GDP per capita, PPP](https://data.worldbank.org/indicator/NY.GDP.PCAP.PP.CD)
- [Wikipedia, countries by GDP (PPP) per capita](https://en.wikipedia.org/wiki/List_of_countries_by_GDP_(PPP)_per_capita) (IMF and CIA figures)
- [ONS, regional GDP, 1998 to 2024](https://www.ons.gov.uk/economy/grossdomesticproductgdp/bulletins/regionaleconomicactivitybygrossdomesticproductuk/latest)
- [Wikipedia, FIVB Senior World Rankings](https://en.wikipedia.org/wiki/FIVB_Senior_World_Rankings) and its data modules
- Wikipedia, results: [Olympics](https://en.wikipedia.org/wiki/Volleyball_at_the_Summer_Olympics), [men's](https://en.wikipedia.org/wiki/FIVB_Men%27s_Volleyball_World_Cup) and [women's](https://en.wikipedia.org/wiki/FIVB_Women%27s_Volleyball_World_Cup) World Championships
- Players: [Italy](https://www.statista.com/statistics/1032592/number-of-members-of-the-italian-volleyball-federation-by-role/), [Germany](https://www.volleyball-verband.de/de/redaktion/2025/november/verband--volleyball-in-deutschland-weiter-auf-wachstumskurs/), [France](https://extranet.ffvb.org/data/Files/Instances_ffvb/ag_ffvb/ag2025/Brochure/AG2025_D9_Rapport_Moral.pdf)
- Crowds: [Poland](https://en.wikipedia.org/wiki/2024%E2%80%9325_PlusLiga), [Italy](https://en.ilsole24ore.com/art/the-italian-volleyball-boom-record-spectator-funds-and-social-strategies-AHSr1gj)
- Fans: [Brazil](https://www.nielsen.com/wp-content/uploads/sites/2/2022/07/Nielsen-World-Football-Report-2022.pdf), [USA](https://youthsportsbusinessreport.com/volleyball-global-reach-1-2-billion-nielsen/) (read from a search summary: the page that gave the 27 % wasn't confirmed), [Philippines](https://philstar.com/world/2024/10/01/2389323/worlds-most-popular-spectator-sport), [Southeast Asia](https://www.nielsen.com/news-center/2024/nielsen-sports-japan-report-ranking-the-popularity-of-17-sports-in-21-countries/)
- Great Britain: [Volleyball England](https://volleyballengland.org/national-teams/england-national-teams), [Wikipedia, GB men](https://en.wikipedia.org/wiki/Great_Britain_men%27s_national_volleyball_team)
