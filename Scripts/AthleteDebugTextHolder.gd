extends Node3D
const Enums = preload("res://Scripts/World/Enums.gd")

var camera
var text:RichTextLabel
var athlete:Athlete
func _ready():
	camera = get_node("/root/MatchScene/Camera3D")
	text = $RichTextLabel
	athlete = $"../../"
	text.text = athlete.stats.last_name


func _process(_delta):
	var screen_pos = camera.unproject_position(global_transform.origin)
	text.set_position(screen_pos+Vector2.ONE)
	if !athlete.team.data.is_human:
		text.set("custom_colors/default_color",Color(1,1,0))
	if athlete.stats.role && athlete.stateMachine.currentState:
		text.text = athlete.stats.last_name + " " +  str(athlete.stats.rotation_position) + "\n"  +\
		"role: " + Enums.Role.keys()[athlete.stats.role] + "\n" + \
		"state: " + str(athlete.stateMachine.currentState.nameOfState)
		if athlete.stateMachine.currentState == athlete.spikeState:
			text.text += "\n" + athlete.spikeState.SpikeState.keys()[athlete.spikeState.spikeState]
		if athlete.stateMachine.currentState == athlete.blockState:
			text.text += "\n" + athlete.blockState.InternalBlockState.keys()[athlete.blockState.internalBlockState]
#			if athlete.blockState.blockingTarget:
#				text.text += "\n" + athlete.blockState.blockingTarget.stats.last_name + " target"
