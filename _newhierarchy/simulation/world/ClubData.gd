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
## E3 (Ledger): the season's entries ({"reason", "amount", "note"}), the balance it opened
## with, its year, and past seasons' summaries.
var ledger: Array[Dictionary] = []
var ledger_opening: float = 0.0
var ledger_year: int = 0
var ledger_history: Array[Dictionary] = []
## E3 (Stadium): seats in the club's home arena; 0 until the career gives it one.
var stadium_capacity: int = 0
## E3 (Sponsors): {"name", "base", "clause": {"kind", …}, "bonus"}; empty until the career gives one.
var sponsor: Dictionary = {}
## E3: the club's last results, 1 a win and 0 a loss, newest last (for gate takings).
var form: Array = []
var team: TeamData
