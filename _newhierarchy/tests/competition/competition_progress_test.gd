extends "res://_newhierarchy/tests/framework/TestCase.gd"

## Day by day (C3): a competition played one round slot at a time gives exactly what the
## runner gives played whole, for a league with play-offs and for a cup.

func test_round_by_round_matches_the_whole_run() -> void:
	for case in [[CompetitionFormat.league(true, 8), 10], [CompetitionFormat.cup(), 11], [CompetitionFormat.olympics(), 12]]:
		var format: CompetitionFormat = case[0]
		var teams: Array = []
		for i in range(int(case[1])):
			teams.append("T%02d" % i)
		var play := _fake_play()
		var whole := CompetitionRunner.run(format, teams, play)
		var progress := CompetitionProgress.new(format, teams)
		var slots := 0
		var guard := 0
		while not progress.is_finished() and guard < 500:
			var fixtures := progress.next_fixtures()
			var slot_keys := {}
			for fixture in fixtures:
				slot_keys[SeasonSchedule.slot_key(fixture)] = true
				progress.record(fixture["key"], play.call(fixture["home"], fixture["away"], fixture["key"]))
			check_eq(slot_keys.size(), 1, "%s: one slot at a time" % format.id)
			slots += 1
			guard += 1
		var stepped := progress.outcome()
		check_eq(stepped["champion"], whole["champion"], "%s: the same champion" % format.id)
		check_eq(stepped["ranking"], whole["ranking"], "%s: the same ranking" % format.id)
		check_eq(stepped["results"].size(), whole["results"].size(), "%s: every match (%d slots)" % [format.id, slots])

## Made-up results that depend on the teams and the key, never on the order of play.
func _fake_play() -> Callable:
	return func(home: String, away: String, key: String) -> Array:
		var h := absi(hash(key))
		var home_wins := (h % 3) != 0 if home < away else (h % 3) == 0
		var sets: Array = []
		var won := 0
		var lost := 0
		var i := 0
		while won < 3 and lost < 3:
			var home_set := ((h >> i) & 1) == 1 if i < 4 else home_wins
			if home_set == home_wins or (won < 2 and lost < 2):
				sets.append(Vector2i(25, 20) if home_set else Vector2i(20, 25))
				if home_set:
					won += 1
				else:
					lost += 1
			else:
				sets.append(Vector2i(25, 20) if home_wins else Vector2i(20, 25))
				if home_wins:
					won += 1
				else:
					lost += 1
			i += 1
		return sets
