extends "res://_newhierarchy/tests/framework/TestCase.gd"

## CHANGELOG.md's summary rows match the entries in docs/changelog/ (tools/docs/ChangelogIndex.gd).

const Index := preload("res://_newhierarchy/tools/docs/ChangelogIndex.gd")


func test_the_changelog_index_matches_its_entries() -> void:
	var problems := Index.check()
	check(problems.is_empty(), "CHANGELOG.md is out of step with docs/changelog/ (fix links with `%s -- --fix`; write missing rows by hand):\n  %s"
		% [Index.COMMAND, "\n  ".join(problems)])


func test_anchors_and_phases() -> void:
	check_eq(Index.anchor("M11b.1"), "m11b-1", "lower case, dots as dashes")
	check_eq(Index.phase_of("C5.3.1"), 4, "C is Phase 4")
	check_eq(Index.phase_of("V3"), 2, "animation is Phase 2")
