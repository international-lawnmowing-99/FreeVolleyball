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
## A2 (decision 84): the club's training plan (TrainingModel: area -> share of the time;
## empty: the assistant's default), and per-player overrides (athlete id -> plan). Set by
## the manager with TrainingPlanCommand; the training itself runs by itself.
var training_plan: Dictionary = {}
var training_overrides: Dictionary = {}
var team: TeamData
## U7: the club's colours, crest recipe and kits (ClubIdentity). Data the sim never reads for
## play; null only until WorldGenerator (or WorldSave, for an older save) gives it one.
var identity: ClubIdentity
