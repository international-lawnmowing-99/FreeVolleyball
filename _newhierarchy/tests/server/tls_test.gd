extends "res://_newhierarchy/tests/framework/TestCase.gd"

## N2.1: the server serves `wss://` itself when given TLS options. Each run makes its own
## self-signed certificate for "localhost" (nothing is committed or written to res://), listens
## on a free localhost port the system picks, and a client that trusts only that certificate
## says hello and gets a room over TLS. A plain ws:// client, and a client that doesn't trust the
## certificate, get nowhere. Every wait has a deadline, so a broken handshake fails instead of
## hanging.

const ServerMain = preload("res://_newhierarchy/server/server_main.gd")

## How long a step may take. Loopback TLS takes milliseconds; the margin is for a busy machine.
const STEP_MS := 5000

var _key: CryptoKey
var _cert: X509Certificate
var _transport: WebSocketServerTransport
var _clients: Array = []

func test_a_client_says_hello_and_gets_a_room_over_wss() -> void:
	_serve(TLSOptions.server(_own_key(), _own_cert()))
	check(_transport.uses_tls(), "the transport serves TLS")
	var client := _client("wss", TLSOptions.client(_own_cert(), "localhost"))
	check(_pump_until(func() -> bool: return client.token != ""), "welcomed with a token over wss://")
	client.send("create_room", {"seed": 5})
	check(_pump_until(func() -> bool: return client.room != ""), "a room created over wss://")
	check(client.errors.is_empty(), "no errors (%s)" % str(client.errors))
	_stop()

func test_the_certificate_and_key_load_from_pem_files() -> void:
	var folder := "user://tls_test_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(folder)
	var cert_path := folder + "/cert.pem"
	var key_path := folder + "/key.pem"
	check_eq(_own_cert().save(cert_path), OK, "certificate saved")
	check_eq(_own_key().save(key_path), OK, "key saved")
	var tls := WebSocketServerTransport.tls_from_files(cert_path, key_path)
	DirAccess.remove_absolute(cert_path)
	DirAccess.remove_absolute(key_path)
	DirAccess.remove_absolute(folder)
	check(tls != null, "TLS options from the files (what --tls-cert= and --tls-key= do)")
	if tls == null:
		return
	_serve(tls)
	var client := _client("wss", TLSOptions.client(_own_cert(), "localhost"))
	check(_pump_until(func() -> bool: return client.token != ""), "welcomed over wss:// with the loaded certificate")
	_stop()

func test_plain_ws_and_untrusting_clients_get_nowhere() -> void:
	# mbedTLS reports each refused handshake as an engine error; here that's the point.
	expect_errors("TLS handshake error")
	_serve(TLSOptions.server(_own_key(), _own_cert()))
	var plain := _client("ws", null)
	# The system's trusted certificates don't include ours.
	var untrusting := _client("wss", TLSOptions.client(null, "localhost"))
	check(_pump_until(func() -> bool: return plain.is_closed() and untrusting.is_closed()), "both connections close")
	check_eq(plain.token, "", "the plain ws:// client was never welcomed")
	check_eq(untrusting.token, "", "nor the one that doesn't trust the certificate")
	_stop()

## A fresh 2048-bit key and a self-signed certificate for localhost, made once per run.
func _own_key() -> CryptoKey:
	if _key == null:
		_key = Crypto.new().generate_rsa(2048)
	return _key

func _own_cert() -> X509Certificate:
	if _cert == null:
		_cert = Crypto.new().generate_self_signed_certificate(_own_key(), "CN=localhost,O=FreeVolleyball test,C=AU")
	return _cert

func _serve(tls: TLSOptions) -> void:
	_transport = WebSocketServerTransport.new(RoomManager.new(ServerMain.teams_for_seed))
	check_eq(_transport.listen(0, "127.0.0.1", tls), OK, "listening on a free port")
	check(_transport.port > 0, "the system gave a port (%d)" % _transport.port)
	_clients = []

func _client(scheme: String, tls: TLSOptions) -> WebSocketMatchClient:
	var client := WebSocketMatchClient.new("%s://127.0.0.1:%d" % [scheme, _transport.port])
	client.tls_options = tls
	check_eq(client.connect_to_server(), OK, "%s client connecting" % scheme)
	_clients.append(client)
	return client

func _stop() -> void:
	for client in _clients:
		client.disconnect_from_server()
	_transport.stop()

func _pump_until(done: Callable, limit_ms: int = STEP_MS) -> bool:
	var deadline := Time.get_ticks_msec() + limit_ms
	while Time.get_ticks_msec() < deadline:
		_transport.poll()
		for client in _clients:
			client.poll()
		if done.call():
			return true
		OS.delay_msec(1)
	return false
