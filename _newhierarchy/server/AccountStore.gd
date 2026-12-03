class_name AccountStore
extends RefCounted

## A server's accounts (N3): registration, login with hashed passwords, login tokens that
## expire, and each account's mute and block lists. Accounts are per server (decision 31:
## anyone can run one); the official server's global accounts come with N8/N13.
##
## Passwords are stored as PBKDF2-HMAC-SHA256 with a random salt per account and
## HASH_ITERATIONS rounds, compared in constant time. Tokens are random and kept only as
## their SHA-256, so a leaked store doesn't hand out logins. Times are passed in (seconds,
## from Time.get_unix_time_from_system() on a live server) so tests control the clock.

const HASH_ITERATIONS := 20000
const TOKEN_LIFETIME := 30 * 24 * 3600
const NAME_PATTERN := "^[A-Za-z0-9_]{3,20}$"
const MIN_PASSWORD := 8

## lower-case name -> {"name", "salt", "hash", "iterations", "muted": [], "blocked": []}
var accounts: Dictionary = {}
## SHA-256 of a token (hex) -> {"account": lower-case name, "expires": seconds}
var tokens: Dictionary = {}
var _crypto := Crypto.new()
var _name_check := RegEx.create_from_string(NAME_PATTERN)

## "" when registered, else why not.
func register(name: String, password: String) -> String:
	if _name_check.search(name) == null:
		return "a name is 3 to 20 letters, digits or underscores"
	if accounts.has(name.to_lower()):
		return "that name is taken"
	if password.length() < MIN_PASSWORD:
		return "a password needs at least %d characters" % MIN_PASSWORD
	var salt := _crypto.generate_random_bytes(16)
	accounts[name.to_lower()] = {"name": name, "salt": salt.hex_encode(), "iterations": HASH_ITERATIONS,
		"hash": pbkdf2(password.to_utf8_buffer(), salt, HASH_ITERATIONS).hex_encode(), "muted": [], "blocked": []}
	return ""

## {"token", "expires", "name"} on success, else {"error"}. The same answer for an unknown
## name and a wrong password, so names can't be probed.
func login(name: String, password: String, now: float) -> Dictionary:
	var account: Dictionary = accounts.get(name.to_lower(), {})
	if account.is_empty():
		pbkdf2(password.to_utf8_buffer(), PackedByteArray([0]), HASH_ITERATIONS)  # same cost either way
		return {"error": "wrong name or password"}
	var hash := pbkdf2(password.to_utf8_buffer(), str(account["salt"]).hex_decode(), int(account["iterations"]))
	if not _crypto.constant_time_compare(hash, str(account["hash"]).hex_decode()):
		return {"error": "wrong name or password"}
	var token := _crypto.generate_random_bytes(32).hex_encode()
	var expires := now + TOKEN_LIFETIME
	tokens[_token_key(token)] = {"account": name.to_lower(), "expires": expires}
	return {"token": token, "expires": expires, "name": account["name"]}

## The account name a token logs in, or "" if it is unknown or has expired.
func account_for_token(token: String, now: float) -> String:
	var key := _token_key(token)
	var entry: Dictionary = tokens.get(key, {})
	if entry.is_empty():
		return ""
	if now >= float(entry["expires"]):
		tokens.erase(key)
		return ""
	return str(accounts[entry["account"]]["name"])

func logout(token: String) -> void:
	tokens.erase(_token_key(token))

## Drops every expired token.
func expire_tokens(now: float) -> void:
	for key in tokens.keys():
		if now >= float(tokens[key]["expires"]):
			tokens.erase(key)

## Mute (don't show their chat) and block (no chat, no invites, no matches) lists.
func mute(name: String, other: String) -> String:
	return _add_to(name, other, "muted")

func unmute(name: String, other: String) -> void:
	_remove_from(name, other, "muted")

func block(name: String, other: String) -> String:
	return _add_to(name, other, "blocked")

func unblock(name: String, other: String) -> void:
	_remove_from(name, other, "blocked")

func has_muted(name: String, other: String) -> bool:
	return (accounts.get(name.to_lower(), {}).get("muted", []) as Array).has(other.to_lower())

## Whether either has blocked the other: blocking works both ways for invites and matches.
func blocked_between(a: String, b: String) -> bool:
	return (accounts.get(a.to_lower(), {}).get("blocked", []) as Array).has(b.to_lower()) \
		or (accounts.get(b.to_lower(), {}).get("blocked", []) as Array).has(a.to_lower())

func to_dict() -> Dictionary:
	return {"accounts": accounts.duplicate(true), "tokens": tokens.duplicate(true)}

static func from_dict(data: Dictionary) -> AccountStore:
	var store := AccountStore.new()
	store.accounts = (data.get("accounts", {}) as Dictionary).duplicate(true)
	store.tokens = (data.get("tokens", {}) as Dictionary).duplicate(true)
	return store

## PBKDF2 with HMAC-SHA256, one 32-byte block (RFC 8018).
func pbkdf2(password: PackedByteArray, salt: PackedByteArray, iterations: int) -> PackedByteArray:
	var block_salt := salt.duplicate()
	block_salt.append_array(PackedByteArray([0, 0, 0, 1]))
	var u := _crypto.hmac_digest(HashingContext.HASH_SHA256, password, block_salt)
	var result := u.duplicate()
	for _i in range(1, iterations):
		u = _crypto.hmac_digest(HashingContext.HASH_SHA256, password, u)
		for j in range(result.size()):
			result[j] = result[j] ^ u[j]
	return result

func _add_to(name: String, other: String, list_name: String) -> String:
	if not accounts.has(name.to_lower()) or not accounts.has(other.to_lower()):
		return "no such account"
	if name.to_lower() == other.to_lower():
		return "not yourself"
	var list: Array = accounts[name.to_lower()][list_name]
	if not list.has(other.to_lower()):
		list.append(other.to_lower())
	return ""

func _remove_from(name: String, other: String, list_name: String) -> void:
	if accounts.has(name.to_lower()):
		(accounts[name.to_lower()][list_name] as Array).erase(other.to_lower())

static func _token_key(token: String) -> String:
	return token.sha256_text()
