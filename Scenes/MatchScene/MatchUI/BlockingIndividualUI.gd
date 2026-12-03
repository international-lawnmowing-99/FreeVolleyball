extends Control
class_name BlockingIndividualUI

var athlete:Athlete

func Populate(title:String, isPseudo:bool, _athlete:Athlete, otherTeam:TeamNode):
	if !_athlete || !otherTeam:
		Console.AddNewLine("!!! ERROR: blocker does not exist from UI's perspective !!!")
		return
	athlete = _athlete

	$Background/Title.text = title
	$Background/Name.text = athlete.stats.first_name + " " + athlete.stats.last_name
	$Background/ScrollContainer/MainContent/InfoLabels/Role.text = "Role: " + Enums.Role.keys()[athlete.stats.role]

	if isPseudo:
		$Background/ScrollContainer/MainContent/InfoLabels/RotationPosition.text = "Rotation Position: " + str(athlete.pseudoRotationPosition)
	else:
		$Background/ScrollContainer/MainContent/InfoLabels/RotationPosition.text = "Rotation Position: " + str(athlete.stats.rotation_position)

	$Background/ScrollContainer/MainContent/InfoLabels/BlockSkill.text = "Block: " + str("%.0f" %athlete.stats.block)
	$Background/ScrollContainer/MainContent/InfoLabels/BlockReach.text = "Block Reach: " + str(roundf(athlete.stats.block_height *100))+ "cm"
	$Background/ScrollContainer/MainContent/InfoLabels/Speed.text = "Speed: " + str("%.0f" %athlete.stats.speed)

	var i:int = 0
	$Background/ScrollContainer/MainContent/CommitBlockOptionsUI/CommitBlockTargetOptionButton.clear()
	$Background/ScrollContainer/MainContent/AnticipateAttacker/AnticipateAttackerOptionButton.clear()
	$Background/ScrollContainer/MainContent/AnticipateAttacker/AnticipateAttackerOptionButton.add_item("None")
	for oppositionPlayer in otherTeam.courtPlayerNodes:
		$Background/ScrollContainer/MainContent/CommitBlockOptionsUI/CommitBlockTargetOptionButton.add_item(oppositionPlayer.stats.first_name + " " + oppositionPlayer.stats.last_name, i)
		$Background/ScrollContainer/MainContent/AnticipateAttacker/AnticipateAttackerOptionButton.add_item(oppositionPlayer.stats.first_name + " " + oppositionPlayer.stats.last_name, i + 1)
		i += 1

	if athlete.blockState.isCommitBlocking:
		$Background/ScrollContainer/MainContent/BlockType/BlockTypeOptionButton.select(0)
		var commitTargetIndex = otherTeam.courtPlayerNodes.find(athlete.blockState.commitBlockTarget)
		$Background/ScrollContainer/MainContent/CommitBlockOptionsUI/CommitBlockTargetOptionButton.select(commitTargetIndex)
		$Background/ScrollContainer/MainContent/CommitBlockOptionsUI.show()
	else:
		$Background/ScrollContainer/MainContent/BlockType/BlockTypeOptionButton.select(1)
		$Background/ScrollContainer/MainContent/CommitBlockOptionsUI.hide()

	$Background/ScrollContainer/MainContent/ExcludeFromBlockCheckBox.set_pressed_no_signal(athlete.blockState.excludedFromBlock)
	$Background/ScrollContainer/MainContent/StartingPosition/StartingPositionHSlider.value = athlete.blockState.startingWidth


func _on_block_type_option_button_item_selected(index):
	# 0 is commit, 1 is react
	match index:
		0:
			$Background/ScrollContainer/MainContent/CommitBlockOptionsUI.show()
			athlete.blockState.isCommitBlocking = true
		1:
			$Background/ScrollContainer/MainContent/CommitBlockOptionsUI.hide()
			athlete.blockState.isCommitBlocking = false


func _on_starting_position_h_slider_value_changed(value):
	$Background/ScrollContainer/MainContent/StartingPosition/StartingPositionDistance.text = str(value)
	athlete.blockState.startingWidth = value
	pass # Replace with function body.


func _on_exclude_from_block_check_box_toggled(button_pressed):
	athlete.blockState.excludedFromBlock = button_pressed

func _on_commitment_percent_h_slider_value_changed(value):
	var text
	if value <= 0:
		text = "Always commit to target"
	else:
		text = str("%.0f" % (value)) + "%"
	$Background/ScrollContainer/MainContent/CommitBlockOptionsUI/CommitmentPercentLabel.text = text
