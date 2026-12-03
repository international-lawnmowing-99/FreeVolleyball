class_name ClubData
extends RefCounted

## A club (W3): its identity and standing, and the TeamData that plays its matches.
## Club names are placeholders ("<nation> VC <n>") until name and city data exist.

var id: String = ""
var name: String = ""
var nation_id: String = ""
var tier: int = 0
## 0..1, highest for the best club in the strongest league.
var reputation: float = 0.0
## Yearly budget in US dollars, from reputation and the nation's GDP per person.
var budget: float = 0.0
## 0..1: training and youth facilities (A2, A4).
var facilities: float = 0.0
## E3: money in the bank (US dollars): transfer fees and the season's income less its
## wages go through it.
var balance: float = 0.0
var team: TeamData
