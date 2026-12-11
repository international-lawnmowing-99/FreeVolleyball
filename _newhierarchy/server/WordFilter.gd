class_name WordFilter
extends RefCounted

## The word filter for free text players send each other (N14.1): chat lines (in rooms and the
## lobby) are masked, and account names, which every chat line carries, are refused. Kept
## deliberately simple, so an admin can predict what it does:
##
## - The list is the server's `wordfilter.txt` in its data folder (ServerStore): one word per
##   line; blank lines and lines starting with `#` are ignored. No file, or an empty one, means
##   no filtering, which is the default. The server reads it at start, so a changed list needs
##   a restart.
## - Matching is **whole words, ignoring case**: a word is a run of letters, digits, `@` and `$`,
##   so a listed "ass" masks "ASS" and "a$$" but not "class" or "assess".
## - **Simple leetspeak**: before comparing, both the listed words and the text's words have
##   0→o, 1→i, 3→e, 4→a, 5→s, 7→t, @→a and $→s, so "sh1t" matches a listed "shit". Nothing
##   cleverer (no spacing tricks, repeated letters or look-alike letters): a determined player
##   can get round it, and reports and bans are the answer to that.
## - A matched word becomes asterisks of the same length ("you ****!"); the rest of the line is
##   untouched.
## - An account name is split at underscores; a name with a listed word as one of its parts, or
##   as the whole name without underscores, is refused at registration.

const LEET := {"0": "o", "1": "i", "3": "e", "4": "a", "5": "s", "7": "t", "@": "a", "$": "s"}

## Normalised word -> true.
var words: Dictionary = {}
var _word_pattern := RegEx.create_from_string("[\\p{L}\\p{N}@$]+")

static func from_text(text: String) -> WordFilter:
	var filter := WordFilter.new()
	for line in text.split("\n"):
		var entry := line.strip_edges()
		if entry.is_empty() or entry.begins_with("#"):
			continue
		filter.words[normalise(entry)] = true
	return filter

## The filter in `path`: {"filter": WordFilter, "error": ""}, an empty filter when there is no
## file, or {"filter": null, "error"} when it is there but can't be read.
static func load_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"filter": WordFilter.new(), "error": ""}
	var text := FileAccess.get_file_as_string(path)
	if text == "" and FileAccess.get_open_error() != OK:
		return {"filter": null, "error": "can't read %s (%s)" % [path, error_string(FileAccess.get_open_error())]}
	return {"filter": from_text(text), "error": ""}

static func normalise(word: String) -> String:
	var out := ""
	for character in word.to_lower():
		out += LEET.get(character, character)
	return out

func is_empty() -> bool:
	return words.is_empty()

## `text` with every listed word masked by asterisks.
func mask(text: String) -> String:
	if words.is_empty():
		return text
	var out := text
	for found in _word_pattern.search_all(text):
		if words.has(normalise(found.get_string())):
			out = out.substr(0, found.get_start()) + "*".repeat(found.get_end() - found.get_start()) + out.substr(found.get_end())
	return out

## Whether `text` has a listed word.
func matches(text: String) -> bool:
	return mask(text) != text

## Why an account name isn't allowed, or "".
func name_problem(account_name: String) -> String:
	if words.is_empty():
		return ""
	var parts := Array(account_name.split("_", false))
	parts.append(account_name.replace("_", ""))
	for part in parts:
		if words.has(normalise(part)):
			return "that name isn't allowed on this server"
	return ""
