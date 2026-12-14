extends "res://_newhierarchy/tests/framework/TestCase.gd"

## docs/code-map.md's generated list matches the scripts on disk (tools/docs/CodeMapGenerator.gd).

const Generator := preload("res://_newhierarchy/tools/docs/CodeMapGenerator.gd")


func test_the_code_map_is_up_to_date() -> void:
	var text := FileAccess.get_file_as_string(Generator.MAP_PATH)
	var fresh := Generator.updated(text)
	check(fresh != "", "docs/code-map.md has its generated-section markers")
	check(fresh == text, "docs/code-map.md is stale; run `%s`:\n  %s"
		% [Generator.COMMAND, "\n  ".join(Generator.stale_lines(text, 10))])
