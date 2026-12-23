extends "res://tests/test_base.gd"

## Unit tests for TimeManagerAutoLoad formatting, signal emission, manual pause
## vs focus-loss transitions, and headless-safe wake lock state tracking.

const TimeManagerScript: GDScript = preload("res://autoloads/time_manager.gd")

var _time_manager: TimeManagerAutoLoad = null


func before_each() -> void:
	_time_manager = TimeManagerScript.new() as TimeManagerAutoLoad
	if test_root_window != null:
		test_root_window.add_child(_time_manager)


func after_each() -> void:
	if _time_manager != null:
		if _time_manager.get_parent() != null:
			_time_manager.get_parent().remove_child(_time_manager)
		_time_manager.free()
		_time_manager = null


func test_autoload_registration_and_file_existence() -> void:
	assert_file_exists("res://autoloads/time_manager.gd", "TimeManager autoload script must exist.")
	assert_eq(_time_manager.process_mode, Node.PROCESS_MODE_ALWAYS, "TimeManager must use PROCESS_MODE_ALWAYS.")

	var project_file: FileAccess = FileAccess.open("res://project.godot", FileAccess.READ)
	assert_not_null(project_file, "project.godot should be readable.")
	if project_file != null:
		var project_text: String = project_file.get_as_text()
		project_file.close()
		assert_contains(
			project_text,
			"TimeManager=\"*res://autoloads/time_manager.gd\"",
			"project.godot must register TimeManager autoload pointing to res://autoloads/time_manager.gd."
		)


func test_format_time_mm_ss_and_hh_mm_ss() -> void:
	assert_eq(TimeManagerScript.format_time(-10), "00:00", "Negative durations must clamp to 00:00.")
	assert_eq(TimeManagerScript.format_time(0), "00:00", "0 seconds must format as 00:00.")
	assert_eq(TimeManagerScript.format_time(5), "00:05", "5 seconds must zero-pad.")
	assert_eq(TimeManagerScript.format_time(59), "00:59", "59 seconds must format as 00:59.")
	assert_eq(TimeManagerScript.format_time(60), "01:00", "60 seconds must format as 01:00.")
	assert_eq(TimeManagerScript.format_time(605), "10:05", "605 seconds must format as 10:05.")
	assert_eq(TimeManagerScript.format_time(3599), "59:59", "3599 seconds must remain MM:SS.")
	assert_eq(TimeManagerScript.format_time(3600), "01:00:00", "3600 seconds must switch to HH:MM:SS.")
	assert_eq(TimeManagerScript.format_time(3661), "01:01:01", "3661 seconds must format as 01:01:01.")
	assert_eq(TimeManagerScript.format_time(7325), "02:02:05", "7325 seconds must format as 02:02:05.")
	assert_eq(TimeManagerScript.format_time(360000), "100:00:00", "100+ hours must not truncate.")


func test_start_tick_signal_and_reset() -> void:
	var events: Array[Dictionary] = []
	_time_manager.time_updated.connect(func(secs: int, formatted: String) -> void:
		events.append({"seconds": secs, "formatted": formatted})
	)

	_time_manager.start(125)
	assert_eq(_time_manager.get_elapsed_seconds(), 125, "start(125) must set elapsed seconds.")
	assert_eq(_time_manager.get_formatted_time(), "02:05", "start(125) must format as 02:05.")
	assert_true(_time_manager.is_active(), "TimeManager must be active after start().")
	assert_true(_time_manager.is_counting(), "TimeManager must count after start() while focused.")
	assert_eq(events.size(), 1, "start() must emit time_updated once.")
	assert_eq(int(events[0]["seconds"]), 125, "First emission seconds must be 125.")
	assert_eq(events[0]["formatted"] as String, "02:05", "First emission text must be 02:05.")

	# Sub-second deltas must accumulate without emitting until crossing 1.0s.
	_time_manager._process(0.4)
	_time_manager._process(0.5)
	assert_eq(events.size(), 1, "Sub-second accumulation below 1.0s must not emit.")
	assert_eq(_time_manager.get_elapsed_seconds(), 125, "Elapsed seconds must stay at 125 below 1.0s.")

	# Crossing 1.0s emits once and retains 0.1s remainder.
	_time_manager._process(0.2)
	assert_eq(events.size(), 2, "Crossing 1.0s must emit time_updated.")
	assert_eq(int(events[1]["seconds"]), 126, "Elapsed must advance to 126.")
	assert_eq(events[1]["formatted"] as String, "02:06", "Formatted time must advance to 02:06.")

	_time_manager._process(0.9)
	assert_eq(events.size(), 3, "Retained 0.1s + 0.9s must emit time_updated.")
	assert_eq(int(events[2]["seconds"]), 127, "Elapsed must advance to 127.")

	# Frame spike > 1s advances all whole seconds and emits once.
	_time_manager._process(3.5)
	assert_eq(events.size(), 4, "Multi-second delta must emit once with total whole seconds.")
	assert_eq(int(events[3]["seconds"]), 130, "Elapsed must advance by 3 whole seconds to 130.")
	assert_eq(events[3]["formatted"] as String, "02:10", "Formatted time must be 02:10.")

	# Non-positive delta is ignored.
	_time_manager._process(-2.0)
	_time_manager._process(0.0)
	assert_eq(_time_manager.get_elapsed_seconds(), 130, "Non-positive delta must not alter elapsed seconds.")

	_time_manager.reset()
	assert_eq(_time_manager.get_elapsed_seconds(), 0, "reset() must clear elapsed seconds.")
	assert_eq(_time_manager.get_formatted_time(), "00:00", "reset() must reset formatted time to 00:00.")
	assert_false(_time_manager.is_active(), "reset() must mark timer inactive.")
	assert_false(_time_manager.is_counting(), "reset() must stop counting.")
	assert_false(_time_manager.is_manually_paused(), "reset() must clear manual pause.")
	assert_false(_time_manager.is_focus_lost(), "reset() must clear focus loss flag.")
	assert_eq(events.size(), 5, "reset() must emit time_updated with 00:00.")
	assert_eq(int(events[4]["seconds"]), 0, "reset() emission seconds must be 0.")
	assert_eq(events[4]["formatted"] as String, "00:00", "reset() emission formatted string must be 00:00.")

	_time_manager._process(5.0)
	assert_eq(_time_manager.get_elapsed_seconds(), 0, "Timer must not advance after reset().")


func test_start_negative_initial_and_hour_rollover() -> void:
	var events: Array[Dictionary] = []
	_time_manager.time_updated.connect(func(secs: int, formatted: String) -> void:
		events.append({"seconds": secs, "formatted": formatted})
	)

	_time_manager.start(-42)
	assert_eq(_time_manager.get_elapsed_seconds(), 0, "Negative initial_seconds must clamp to 0.")
	assert_eq(events[0]["formatted"] as String, "00:00", "Clamped start must emit 00:00.")

	_time_manager.start(3598)
	assert_eq(_time_manager.get_formatted_time(), "59:58", "3598s must format as 59:58.")
	_time_manager._process(2.0)
	assert_eq(_time_manager.get_elapsed_seconds(), 3600, "Advancing 2s from 3598s must reach 3600s.")
	assert_eq(_time_manager.get_formatted_time(), "01:00:00", "3600s must emit HH:MM:SS format.")
	assert_eq(events[events.size() - 1]["formatted"] as String, "01:00:00", "Signal must emit 01:00:00.")


func test_manual_pause_and_resume() -> void:
	# resume() before start() must remain inactive.
	_time_manager.resume()
	assert_false(_time_manager.is_counting(), "resume() without start() must not start counting.")
	_time_manager._process(4.0)
	assert_eq(_time_manager.get_elapsed_seconds(), 0, "Unstarted timer must not tick after resume().")

	_time_manager.start(10)
	_time_manager.pause()
	assert_true(_time_manager.is_manually_paused(), "pause() must set manual pause flag.")
	assert_false(_time_manager.is_counting(), "pause() must stop counting.")
	_time_manager._process(5.0)
	assert_eq(_time_manager.get_elapsed_seconds(), 10, "Paused timer must not advance.")

	_time_manager.resume()
	assert_false(_time_manager.is_manually_paused(), "resume() must clear manual pause flag.")
	assert_true(_time_manager.is_counting(), "resume() must restore counting when focused.")
	_time_manager._process(2.0)
	assert_eq(_time_manager.get_elapsed_seconds(), 12, "Resumed timer must advance.")


func test_focus_notifications_pause_and_resume() -> void:
	var pairs: Array[Array] = [
		[Node.NOTIFICATION_APPLICATION_FOCUS_OUT, Node.NOTIFICATION_APPLICATION_FOCUS_IN],
		[Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT, Node.NOTIFICATION_WM_WINDOW_FOCUS_IN],
		[Node.NOTIFICATION_APPLICATION_PAUSED, Node.NOTIFICATION_APPLICATION_RESUMED],
	]

	_time_manager.start(0)
	var expected_seconds: int = 0
	for pair: Array in pairs:
		var out_notif: int = int(pair[0])
		var in_notif: int = int(pair[1])

		_time_manager.notification(out_notif)
		assert_true(_time_manager.is_focus_lost(), "Notification %d must mark focus lost." % out_notif)
		assert_false(_time_manager.is_counting(), "Notification %d must pause counting." % out_notif)
		assert_false(_time_manager.is_wake_lock_active(), "Notification %d must release wake lock." % out_notif)
		_time_manager._process(5.0)
		assert_eq(_time_manager.get_elapsed_seconds(), expected_seconds, "Elapsed time must freeze during %d." % out_notif)

		_time_manager.notification(in_notif)
		assert_false(_time_manager.is_focus_lost(), "Notification %d must clear focus lost." % in_notif)
		assert_true(_time_manager.is_counting(), "Notification %d must resume counting when not manually paused." % in_notif)
		assert_true(_time_manager.is_wake_lock_active(), "Notification %d must restore wake lock." % in_notif)
		_time_manager._process(1.0)
		expected_seconds += 1
		assert_eq(_time_manager.get_elapsed_seconds(), expected_seconds, "Elapsed time must advance after %d." % in_notif)


func test_manual_pause_persists_across_focus_round_trip() -> void:
	_time_manager.start(20)
	_time_manager.pause()
	_time_manager.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_time_manager.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	assert_true(_time_manager.is_manually_paused(), "Focus in must not clear manual pause.")
	assert_false(_time_manager.is_counting(), "Timer must stay paused after focus return while manually paused.")
	assert_false(_time_manager.is_wake_lock_active(), "Wake lock must stay off while manually paused.")
	_time_manager._process(4.0)
	assert_eq(_time_manager.get_elapsed_seconds(), 20, "Manually paused timer must not tick after focus in.")

	_time_manager.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	assert_false(_time_manager.is_counting(), "Application resumed must not override manual pause.")

	_time_manager.resume()
	assert_true(_time_manager.is_counting(), "Explicit resume() must restart counting once focused.")
	_time_manager._process(3.0)
	assert_eq(_time_manager.get_elapsed_seconds(), 23, "Elapsed time must advance after explicit resume().")


func test_start_and_resume_while_focus_lost() -> void:
	_time_manager.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	_time_manager.start(10)
	assert_false(_time_manager.is_counting(), "Starting while unfocused must not advance until focus returns.")
	assert_false(_time_manager.is_wake_lock_active(), "Wake lock must remain off while unfocused.")
	_time_manager._process(3.0)
	assert_eq(_time_manager.get_elapsed_seconds(), 10, "Unfocused started timer must not tick.")

	_time_manager.pause()
	_time_manager.resume()
	assert_false(_time_manager.is_counting(), "resume() while unfocused must stay paused until focus returns.")

	_time_manager.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	assert_true(_time_manager.is_counting(), "Counting must begin once focus returns.")
	assert_true(_time_manager.is_wake_lock_active(), "Wake lock must activate once focus returns.")
	_time_manager._process(2.0)
	assert_eq(_time_manager.get_elapsed_seconds(), 12, "Timer must advance once focused.")


func test_headless_wake_lock_state_transitions() -> void:
	assert_false(_time_manager.is_wake_lock_active(), "Wake lock must start inactive.")
	_time_manager.start(0)
	assert_true(_time_manager.is_wake_lock_active(), "Wake lock must activate during active focused play.")
	_time_manager.pause()
	assert_false(_time_manager.is_wake_lock_active(), "Wake lock must deactivate on pause().")
	_time_manager.resume()
	assert_true(_time_manager.is_wake_lock_active(), "Wake lock must reactivate on resume().")
	_time_manager._notification(Node.NOTIFICATION_EXIT_TREE)
	assert_false(_time_manager.is_wake_lock_active(), "Wake lock must deactivate on exit tree.")
