class_name TimeManagerAutoLoad
extends Node

## Focus-aware active gameplay timer and screen wake-lock AutoLoad.
##
## Registered as the `TimeManager` singleton in `project.godot`. Uses the distinct
## `class_name TimeManagerAutoLoad` so headless unit tests can instantiate it
## directly without colliding with the autoload singleton identifier.
## Counts active whole seconds while focused and not manually paused, pausing
## automatically on background/focus-out notifications and managing mobile wake lock.

signal time_updated(seconds: int, formatted_str: String)

const SECONDS_PER_MINUTE: int = 60
const SECONDS_PER_HOUR: int = 3600

var _elapsed_seconds: int = 0
var _fractional_seconds: float = 0.0
var _is_running: bool = false
var _is_manually_paused: bool = false
var _is_focus_lost: bool = false
var _wake_lock_active: bool = false


func _init() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_update_wake_lock()


func _process(delta: float) -> void:
	if not is_counting() or delta <= 0.0:
		return

	_fractional_seconds += delta
	if _fractional_seconds < 1.0:
		return

	var whole_seconds: int = int(floor(_fractional_seconds))
	_fractional_seconds -= float(whole_seconds)
	_elapsed_seconds += whole_seconds
	time_updated.emit(_elapsed_seconds, get_formatted_time())


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_WINDOW_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED:
			_is_focus_lost = true
			_update_wake_lock()
		NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_WM_WINDOW_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED:
			_is_focus_lost = false
			_update_wake_lock()
		NOTIFICATION_EXIT_TREE:
			_set_wake_lock(false)


## Starts or restarts active time tracking from `initial_seconds` (clamped >= 0).
## Clears manual pause and emits `time_updated` immediately with the starting time.
func start(initial_seconds: int = 0) -> void:
	_elapsed_seconds = maxi(0, initial_seconds)
	_fractional_seconds = 0.0
	_is_running = true
	_is_manually_paused = false
	_update_wake_lock()
	time_updated.emit(_elapsed_seconds, get_formatted_time())


## Pauses counting due to a modal/manual pause state and releases wake lock.
func pause() -> void:
	_is_manually_paused = true
	_update_wake_lock()


## Clears manual pause. Counting resumes immediately only if started and focused.
func resume() -> void:
	_is_manually_paused = false
	_update_wake_lock()


## Stops tracking, clears elapsed time and pause flags, releases wake lock,
## and emits `time_updated` with `0` / `"00:00"`.
func reset() -> void:
	_elapsed_seconds = 0
	_fractional_seconds = 0.0
	_is_running = false
	_is_manually_paused = false
	_is_focus_lost = false
	_update_wake_lock()
	time_updated.emit(_elapsed_seconds, get_formatted_time())


## Returns accumulated active play time in whole seconds.
func get_elapsed_seconds() -> int:
	return _elapsed_seconds


## Returns formatted active play time (`MM:SS` below 3600s, `HH:MM:SS` at 3600s+).
func get_formatted_time() -> String:
	return format_time(_elapsed_seconds)


## Formats `total_seconds` as `MM:SS` below 3600 seconds or `HH:MM:SS` at 3600+.
static func format_time(total_seconds: int) -> String:
	var clamped: int = maxi(0, total_seconds)
	if clamped < SECONDS_PER_HOUR:
		var minutes: int = clamped / SECONDS_PER_MINUTE
		var seconds: int = clamped % SECONDS_PER_MINUTE
		return "%02d:%02d" % [minutes, seconds]

	var hours: int = clamped / SECONDS_PER_HOUR
	var rem_minutes: int = (clamped % SECONDS_PER_HOUR) / SECONDS_PER_MINUTE
	var rem_seconds: int = clamped % SECONDS_PER_MINUTE
	return "%02d:%02d:%02d" % [hours, rem_minutes, rem_seconds]


## Returns true once `start()` has been called and before `reset()`.
func is_active() -> bool:
	return _is_running


## Returns true when actively advancing time (started, not manually paused, and focused).
func is_counting() -> bool:
	return _is_running and not _is_manually_paused and not _is_focus_lost


func is_manually_paused() -> bool:
	return _is_manually_paused


func is_focus_lost() -> bool:
	return _is_focus_lost


func is_wake_lock_active() -> bool:
	return _wake_lock_active


func _update_wake_lock() -> void:
	_set_wake_lock(is_counting())


func _set_wake_lock(enabled: bool) -> void:
	if _wake_lock_active == enabled:
		return
	_wake_lock_active = enabled
	if DisplayServer.get_name() != "headless":
		DisplayServer.screen_set_keep_on(enabled)
