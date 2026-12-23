class_name GameManagerAutoLoad
extends Node

## Runtime AutoLoad coordinator owning the active GameSession lifecycle.
##
## Registered as the `GameManager` singleton in `project.godot`. Uses the distinct
## `class_name GameManagerAutoLoad` so headless unit tests can instantiate it
## directly without colliding with the autoload singleton identifier. Resolves
## `/root/WordBank` dynamically and forwards all GameSession lifecycle signals.

const GameSessionScript: GDScript = preload("res://scripts/game_session.gd")

signal state_changed()
signal word_submitted(entry: Dictionary)
signal submission_rejected(reason: String)
signal run_completed(summary: Dictionary)

var _active_session: GameSession = null
var _word_bank: Node = null


func _ready() -> void:
	if _resolve_word_bank() == null:
		push_warning("GameManager: /root/WordBank was not found during _ready().")


## Injects or clears the WordBank node passed to new and restored sessions.
func set_word_bank(word_bank: Node) -> void:
	if word_bank != null and not word_bank.has_method("is_valid_word"):
		push_warning("GameManager: Injected word_bank does not expose is_valid_word().")
		_word_bank = null
	else:
		_word_bank = word_bank

	if _active_session != null:
		_active_session.set_word_bank(_resolve_word_bank())


## Starts a new Daily Bag run from a deterministic seed and UTC date string.
func start_daily_run(seed_value: int, utc_date: String) -> GameSession:
	return start_run(GameSessionScript.MODE_DAILY, seed_value, utc_date)


## Starts a new Free Play run from an explicit seed.
func start_free_play_run(seed_value: int) -> GameSession:
	return start_run(GameSessionScript.MODE_FREE_PLAY, seed_value, "")


## Starts a new run for the specified mode, attaches it, and forwards its signals.
func start_run(mode: String, seed_value: int, utc_date: String = "") -> GameSession:
	var session: GameSession = GameSessionScript.new(_resolve_word_bank()) as GameSession
	_attach_session(session)
	session.start_new_run(mode, seed_value, utc_date)
	print_debug("GameManager: Active session started (mode='%s', date='%s')." % [session.get_mode(), session.get_utc_date()])
	return session


## Atomically restores a serialized session dictionary without replacing the current
## active session if validation fails.
func restore_session(data: Dictionary) -> bool:
	var candidate: GameSession = GameSessionScript.new(_resolve_word_bank()) as GameSession
	if not candidate.from_dict(data):
		push_warning("GameManager: restore_session() rejected invalid session data.")
		return false

	_attach_session(candidate)
	print_debug("GameManager: Restored %s session (score=%d, words=%d)." % [candidate.get_mode(), candidate.get_score(), candidate.get_words_built()])
	state_changed.emit()
	return true


## Serializes the active session, or returns an empty Dictionary if none is active.
func serialize_active_session() -> Dictionary:
	if _active_session == null:
		return {}
	return _active_session.to_dict()


## Clears the active session, disconnecting any forwarded signal listeners.
func clear_session() -> void:
	if _active_session == null:
		return
	_detach_session(_active_session)
	_active_session = null
	state_changed.emit()


func get_active_session() -> GameSession:
	return _active_session


func has_active_session() -> bool:
	return _active_session != null


func _attach_session(session: GameSession) -> void:
	if _active_session != null:
		_detach_session(_active_session)

	_active_session = session
	_active_session.state_changed.connect(_on_session_state_changed)
	_active_session.word_submitted.connect(_on_session_word_submitted)
	_active_session.submission_rejected.connect(_on_session_submission_rejected)
	_active_session.run_completed.connect(_on_session_run_completed)


func _detach_session(session: GameSession) -> void:
	if session.state_changed.is_connected(_on_session_state_changed):
		session.state_changed.disconnect(_on_session_state_changed)
	if session.word_submitted.is_connected(_on_session_word_submitted):
		session.word_submitted.disconnect(_on_session_word_submitted)
	if session.submission_rejected.is_connected(_on_session_submission_rejected):
		session.submission_rejected.disconnect(_on_session_submission_rejected)
	if session.run_completed.is_connected(_on_session_run_completed):
		session.run_completed.disconnect(_on_session_run_completed)


func _resolve_word_bank() -> Node:
	if _word_bank != null and is_instance_valid(_word_bank) and _word_bank.has_method("is_valid_word"):
		return _word_bank
	return _lookup_autoload("WordBank", "is_valid_word")


func _lookup_autoload(node_name: String, required_method: String) -> Node:
	if is_inside_tree():
		var direct: Node = get_node_or_null("/root/" + node_name)
		if direct != null and direct.has_method(required_method):
			return direct

	var main_loop: MainLoop = Engine.get_main_loop()
	if main_loop is SceneTree:
		var tree: SceneTree = main_loop as SceneTree
		var candidate: Node = tree.root.get_node_or_null(node_name)
		if candidate != null and candidate.has_method(required_method):
			return candidate

	# During SceneTree._init() headless tests, Engine.get_main_loop() is null and
	# is_inside_tree() is false even after root.add_child(). Checking an unparented
	# root Window sibling keeps dynamic lookup accurate without leaking into sub-windows.
	var parent_node: Node = get_parent()
	if parent_node is Window and parent_node.get_parent() == null:
		var sibling: Node = parent_node.get_node_or_null(node_name)
		if sibling != null and sibling.has_method(required_method):
			return sibling

	return null


func _on_session_state_changed() -> void:
	state_changed.emit()


func _on_session_word_submitted(entry: Dictionary) -> void:
	word_submitted.emit(entry)


func _on_session_submission_rejected(reason: String) -> void:
	submission_rejected.emit(reason)


func _on_session_run_completed(summary: Dictionary) -> void:
	run_completed.emit(summary)
