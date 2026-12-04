class_name LeagueData
extends RefCounted

## One tier of a nation's league pyramid (W3): its clubs, the format it plays (C2) and how
## many foreign players a club may field.

var id: String = ""
var nation_id: String = ""
## 0 is the top tier.
var tier: int = 0
var clubs: Array[ClubData] = []
var format: CompetitionFormat
var foreign_player_cap: int = 3
## E2: when its clubs may sign players (TransferWindows), as plain data.
var transfer_windows: Array = []
## Teams that go up and down between this tier and the one below.
var promotion_places: int = 2
