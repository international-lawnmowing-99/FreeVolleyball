extends CanvasLayer
## Loaded on the first line rather than preloaded, so the dedicated server (which never writes
## to this console) doesn't need the line's font (N1.2, ServerFiles.NOT_LOADED).
const CONSOLE_LINE_PATH := "res://Scenes/MatchScene/MatchUI/ConsoleLine.tscn"
var consoleLine: PackedScene

@export var MAXLINES = 36
var existingLines:Array
func AddNewLine(text:String, colour:Color = Color.WHITE):
	print(text)
	if consoleLine == null:
		consoleLine = load(CONSOLE_LINE_PATH)
	var lineOfSuspiciousPowder = consoleLine.instantiate()
	existingLines.append(lineOfSuspiciousPowder)
	lineOfSuspiciousPowder.position = Vector2(50,841)
	lineOfSuspiciousPowder.text = text
	lineOfSuspiciousPowder.modulate = colour

	for line in get_children():
		line.position = Vector2(line.position.x, line.position.y - 20)
	add_child(lineOfSuspiciousPowder)

	if existingLines.size() > MAXLINES:
		#Don't have too many array elements...
		var lineToDelete = existingLines.pop_front()
		if is_instance_valid(lineToDelete):
			lineToDelete.queue_free()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ClearConsole"):
		Clear()


func Clear():
	for child in get_children():
		child.queue_free()
