extends "res://_newhierarchy/tests/framework/TestCase.gd"

## Guards the sim/presentation boundary (the architecture rules in ROADMAP.md): simulation code
## must not reach into UI autoloads, legacy UI state or the scene tree.
## The debug UI that used to live under simulation/ moved to presentation/debug/ in R3, so
## nothing is exempt now; the list stays for a deliberate exception.

const SIM_ROOT := "res://_newhierarchy/simulation"
const EXEMPT: Array[String] = []
const FORBIDDEN := [
	"Console.",
	"GlobalVariables",
	"PlayerChoiceState",
	"get_tree(",
	"get_node(",
	"Maths.",
	# F5: the sim owns its enums in SimEnums; the legacy autoload and its script are off limits.
	"Scripts/World/Enums.gd",
	# F4: the sim's athlete is AthleteData; the legacy athlete class extends it, not the reverse.
	"AthleteStats",
]
## Matches the bare `Enums` autoload (`Enums.Role`) but not `SimEnums.Role`.
var _enums_autoload := RegEx.create_from_string("(^|[^A-Za-z0-9_])Enums\\.")

func test_simulation_has_no_ui_or_autoload_references() -> void:
	var offenders: Array[String] = []
	for path in _gd_files(SIM_ROOT):
		if _is_exempt(path):
			continue
		var lines := FileAccess.get_file_as_string(path).split("\n")
		for i in range(lines.size()):
			var code := lines[i].split("#")[0]
			for token in FORBIDDEN:
				if code.contains(token):
					offenders.append("%s:%d uses %s" % [path, i + 1, token])
			if _enums_autoload.search(code) != null:
				offenders.append("%s:%d uses the Enums autoload (use SimEnums)" % [path, i + 1])
	for offender in offenders:
		fail(offender)

func _is_exempt(path: String) -> bool:
	for prefix in EXEMPT:
		if path.begins_with(prefix):
			return true
	return false

func _gd_files(dir_path: String) -> Array[String]:
	var found: Array[String] = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return found
	for sub in dir.get_directories():
		found.append_array(_gd_files(dir_path.path_join(sub)))
	for file in dir.get_files():
		if file.ends_with(".gd"):
			found.append(dir_path.path_join(file))
	return found
