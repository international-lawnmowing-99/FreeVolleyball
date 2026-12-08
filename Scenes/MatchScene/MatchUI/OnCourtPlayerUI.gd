extends ColorRect
class_name OnCourtPlayer

var athlete:Athlete
@onready var nameTextHolder = $VBoxContainer/Name
@onready var roleTextHolder = $VBoxContainer/Role
@onready var rotationPositionTextHolder = $VBoxContainer/RotationPosition
@onready var freshnessBar:FreshnessBar = $VBoxContainer/FreshnessBar


func UpdateFields():
	nameTextHolder.text = athlete.stats.last_name
	roleTextHolder.text = Enums.Role.keys()[athlete.stats.role]

	if athlete.stats.rotation_position && athlete.stats.rotation_position > 0 && athlete.stats.rotation_position <= 6:
		rotationPositionTextHolder.text = str(athlete.stats.rotation_position)

	else:
		rotationPositionTextHolder.text = ""

	UpdateFreshnessBar(athlete.stats.freshness)

func UpdateFreshnessBar(freshness):
	freshnessBar.UpdateBar(freshness)

## Shows or hides this player's tactics picker (was InteractWithOnCourtPlayerButton.gd, P4.1).
func _on_interact_pressed() -> void:
	var picker: Control = $VBoxContainer/InteractWithOnCourtPlayer/AthleteTacticsPickerUI
	picker.visible = not picker.visible
