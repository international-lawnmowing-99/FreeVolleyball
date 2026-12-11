class_name ServerClock
extends RefCounted

## The dedicated server's clock (N8.2): seconds of the server's running time, carried over
## restarts. It is the time saved at the last shutdown or save (`offset`) plus the time since
## this start, read from an injected source (seconds since some fixed point; by default the
## engine's ticks), so tests run it on a fake one. Rating periods (N8.1), session expiry and
## decision clocks all run on it through `RoomManager.tick()`.
##
## Only running time counts: while the server is down the clock stands still, so a rating
## period is so many hours of the server being up. It never reads the system's date, so
## changing the machine's clock can't close or reopen a period.

## The clock's reading when this run started (what the last save held).
var offset: float = 0.0
var _source: Callable
var _started_at: float = 0.0

func _init(saved_time: float = 0.0, source: Callable = Callable()) -> void:
	offset = maxf(saved_time, 0.0)
	_source = source if source.is_valid() else ServerClock.engine_seconds
	_started_at = float(_source.call())

## The time now, in seconds of running time since the server first started.
func now() -> float:
	return offset + maxf(float(_source.call()) - _started_at, 0.0)

static func engine_seconds() -> float:
	return Time.get_ticks_msec() / 1000.0
