class_name WebSocketServerTransport
extends RefCounted

## The server's network transport (N2): WebSocket connections carrying ServerMessages'
## encoded messages to a RoomManager. Call `poll()` often (the server's main loop does);
## it never blocks. Plain `ws://` here: for web clients a server runs behind TLS, either
## by passing `tls` (a TLSOptions.server(...)) or behind a reverse proxy (N13's guide).
##
## Limits: messages over ServerMessages.MAX_BYTES are refused by the peer's buffer and the
## decoder; a connection sending more than RATE_LIMIT messages in a second has the rest of
## that second's messages refused with an error. (A bot answering every in-rally decision
## sends a few dozen a rally; rooms re-ask a pending decision, so a refused answer can't
## stall a match.)

const RATE_LIMIT := 200

var rooms: RoomManager
var port: int = 0
var _tcp := TCPServer.new()
var _tls: TLSOptions = null
var _peers: Dictionary = {}       # connection id -> WebSocketPeer
var _rate: Dictionary = {}        # connection id -> [second, count]
var _next_connection: int = 1

func _init(room_manager: RoomManager) -> void:
	rooms = room_manager

func listen(listen_port: int, bind_address: String = "127.0.0.1", tls: TLSOptions = null) -> Error:
	_tls = tls
	port = listen_port
	return _tcp.listen(listen_port, bind_address)

func stop() -> void:
	for connection in _peers:
		(_peers[connection] as WebSocketPeer).close()
	_peers.clear()
	_tcp.stop()

func connections() -> int:
	return _peers.size()

func poll() -> void:
	for connection in rooms.take_kicks():
		var kicked: WebSocketPeer = _peers.get(connection)
		if kicked != null:
			kicked.close(4000, "kicked")
	while _tcp.is_connection_available():
		var peer := WebSocketPeer.new()
		peer.inbound_buffer_size = ServerMessages.MAX_BYTES
		peer.outbound_buffer_size = ServerMessages.MAX_BYTES * 4
		if peer.accept_stream(_tcp.take_connection()) == OK:
			_peers["c%d" % _next_connection] = peer
			_next_connection += 1
	_send_all(rooms.tick(Time.get_ticks_msec() / 1000.0), "")
	for connection in _peers.keys():
		var peer: WebSocketPeer = _peers[connection]
		peer.poll()
		var state := peer.get_ready_state()
		if state == WebSocketPeer.STATE_CLOSED:
			_peers.erase(connection)
			_rate.erase(connection)
			rooms.connection_closed(connection)
			continue
		if state != WebSocketPeer.STATE_OPEN:
			continue
		while peer.get_available_packet_count() > 0:
			var bytes := peer.get_packet()
			var replies: Array
			if _over_rate(connection):
				replies = [[connection, ServerMessages.encode(ServerMessages.make("error", {"reason": "too many messages"}))]]
			else:
				replies = rooms.receive(connection, bytes)
			_send_all(replies, connection)

func _over_rate(connection: String) -> bool:
	var second := Time.get_ticks_msec() / 1000
	var entry: Array = _rate.get(connection, [second, 0])
	if int(entry[0]) != second:
		entry = [second, 0]
	entry[1] = int(entry[1]) + 1
	_rate[connection] = entry
	return int(entry[1]) > RATE_LIMIT

## Replies are addressed to sessions; each goes to where that session is connected now.
func _send_all(replies: Array, from_connection: String) -> void:
	for pair in replies:
		var connection := rooms.connection_for(str(pair[0]))
		if connection == "":
			connection = from_connection if str(pair[0]) == from_connection else ""
		var peer: WebSocketPeer = _peers.get(connection)
		if peer != null and peer.get_ready_state() == WebSocketPeer.STATE_OPEN:
			peer.send(pair[1])
