extends "res://_newhierarchy/tests/framework/TestCase.gd"

## N3: per-server accounts. Register, log in, a bad password, token expiry, and the mute
## and block lists.

func test_register_and_log_in() -> void:
	var store := AccountStore.new()
	check_eq(store.register("Lawrence", "perfect-libero"), "", "registered")
	check_eq(store.register("lawrence", "another-one"), "that name is taken", "names are unique, whatever the case")
	check(store.register("x", "long-enough") != "", "too short a name")
	check(store.register("Bad Name!", "long-enough") != "", "no spaces or symbols")
	check(store.register("Shorty", "short") != "", "too short a password")
	var login := store.login("LAWRENCE", "perfect-libero", 1000.0)
	check(login.has("token"), "logs in, whatever the case of the name")
	check_eq(store.account_for_token(login["token"], 1001.0), "Lawrence", "the token names the account")
	var stored: Dictionary = store.accounts["lawrence"]
	check(not str(stored["hash"]).contains("perfect"), "the password isn't stored")
	check(not store.tokens.has(login["token"]), "nor the token itself")

func test_a_bad_password_is_refused() -> void:
	var store := AccountStore.new()
	store.register("Ana", "correct-horse")
	var wrong := store.login("Ana", "battery-staple", 0.0)
	var unknown := store.login("Nobody", "battery-staple", 0.0)
	check_eq(str(wrong.get("error", "")), "wrong name or password", "wrong password")
	check_eq(str(unknown.get("error", "")), str(wrong.get("error", "")), "an unknown name gets the same answer")
	check_false(wrong.has("token"), "and no token")

func test_tokens_expire_and_log_out() -> void:
	var store := AccountStore.new()
	store.register("Bea", "volleyball-1")
	var login := store.login("Bea", "volleyball-1", 0.0)
	var token: String = login["token"]
	check_eq(store.account_for_token(token, AccountStore.TOKEN_LIFETIME - 1.0), "Bea", "valid until it expires")
	check_eq(store.account_for_token(token, AccountStore.TOKEN_LIFETIME), "", "then not")
	var again := store.login("Bea", "volleyball-1", 0.0)
	store.logout(again["token"])
	check_eq(store.account_for_token(again["token"], 1.0), "", "logging out ends it")
	check_eq(store.account_for_token("made-up", 1.0), "", "an unknown token logs nobody in")

func test_mute_block_and_saving() -> void:
	var store := AccountStore.new()
	for name in ["Cleo", "Dani", "Eva"]:
		store.register(name, "a-long-password")
	check_eq(store.mute("Cleo", "Dani"), "", "muted")
	check(store.has_muted("Cleo", "dani") and not store.has_muted("Dani", "Cleo"), "muting is one way")
	check_eq(store.block("Eva", "Cleo"), "", "blocked")
	check(store.blocked_between("Cleo", "Eva") and store.blocked_between("Eva", "Cleo"), "blocking works both ways")
	check_eq(store.block("Eva", "Eva"), "not yourself", "not yourself")
	check_eq(store.mute("Eva", "Nobody"), "no such account", "only real accounts")
	store.unblock("Eva", "Cleo")
	check_false(store.blocked_between("Cleo", "Eva"), "unblocked")
	var loaded := AccountStore.from_dict(JSON.parse_string(JSON.stringify(store.to_dict())))
	check(loaded.login("Dani", "a-long-password", 0.0).has("token"), "a saved store still logs in")
	check(loaded.has_muted("Cleo", "Dani"), "and keeps the lists")

func test_pbkdf2_matches_the_rfc_7914_vector() -> void:
	var store := AccountStore.new()
	var key := store.pbkdf2("passwd".to_utf8_buffer(), "salt".to_utf8_buffer(), 1)
	check_eq(key.hex_encode(), "55ac046e56e3089fec1691c22544b605f94185216dde0465e68b9d57c20dacbc", "PBKDF2-HMAC-SHA256")

func test_log_in_through_the_server() -> void:
	var store := AccountStore.new()
	var server := RoomManager.new(func(_s: int) -> Array: return [], null, store)
	var hello := ServerMessages.make("hello", {"protocol": ServerMessages.PROTOCOL_VERSION, "timeline": MatchTimeline.SCHEMA_VERSION})
	server.receive("c1", ServerMessages.encode(hello))
	var reply := _reply(server.receive("c1", ServerMessages.encode(ServerMessages.make("register", {"name": "Fran", "password": "spike-it-hard"}))))
	check_eq(str(reply["type"]), "registered", "registered over the wire")
	reply = _reply(server.receive("c1", ServerMessages.encode(ServerMessages.make("login", {"name": "Fran", "password": "nope-nope"}))))
	check_eq(str(reply.get("reason", "")), "wrong name or password", "a bad password over the wire")
	reply = _reply(server.receive("c1", ServerMessages.encode(ServerMessages.make("login", {"name": "Fran", "password": "spike-it-hard"}))))
	check_eq(str(reply["type"]), "logged_in", "logged in")
	check_eq(server.account_of("c1"), "Fran", "the session knows its account")
	server.receive("c2", ServerMessages.encode(hello))
	reply = _reply(server.receive("c2", ServerMessages.encode(ServerMessages.make("login", {"account_token": reply["token"]}))))
	check_eq(str(reply["type"]), "logged_in", "another connection logs in with the account token")

static func _reply(replies: Array) -> Dictionary:
	return ServerMessages.decode(replies.back()[1])
