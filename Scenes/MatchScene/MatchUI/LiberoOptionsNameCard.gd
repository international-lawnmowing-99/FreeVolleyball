extends ColorRect

class_name LiberoOptionsNameCard

var athlete:Athlete
@onready var playerLabel:Label = $PlayerLabel
@onready var serveStatusLabel:Label = $ServeStatusLabel
@onready var receiveStatusLabel:Label = $ReceiveStatusLabel
@onready var positionLabel:Label = $PositionLabel

func DisplayAthlete(_athlete:Athlete):
	athlete = _athlete
	playerLabel.text = athlete.stats.last_name + " (" + Enums.Role.keys()[athlete.stats.role] + ")"
	receiveStatusLabel.text = "On court for receive"
	serveStatusLabel.text = "On court for serve"

func CardAthleteWillBeLiberoedOnReceive(libero:Athlete):
	receiveStatusLabel.text = libero.stats.last_name + " will substitute on receive"
func CardAthleteWillBeLiberoedOnServe(libero:Athlete):
	serveStatusLabel.text = libero.stats.last_name + " will substitute on serve"
