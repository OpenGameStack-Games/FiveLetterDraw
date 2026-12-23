class_name CreditsModal
extends Control

## 1930s portrait Credits modal overlay for Five Letter Draw.
##
## Displays Open Game Stack, Audrain Entertainment, and GitHub attribution rows
## with circular monochrome badges and external web link icon buttons. External
## URLs are kept out of visible UI labels and dispatched via an injectable
## Callable defaulting to OS.shell_open() for deterministic headless testing.

const OPEN_GAME_STACK_URL: String = "https://opengamestack.org/"
const AUDRAIN_ENTERTAINMENT_URL: String = "https://audrain.games/"
const GITHUB_REPO_URL: String = "https://github.com/OpenGameStack-Games/FiveLetterDraw"

signal closed()
signal link_opened(url: String)

var _url_opener: Callable = Callable()
var _ogs_link_button: Button = null
var _audrain_link_button: Button = null
var _github_link_button: Button = null
var _close_button: Button = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_cache_nodes()
	_connect_controls()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and visible:
		close_modal()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		close_modal()
		var viewport: Viewport = get_viewport()
		if viewport != null:
			viewport.set_input_as_handled()


## Injects a custom URL handler for unit tests so OS.shell_open() is not called headlessly.
## Pass Callable() to restore default OS.shell_open() dispatch.
func set_url_opener(opener: Callable) -> void:
	_url_opener = opener


## Shows the modal overlay.
func open_modal() -> void:
	if _close_button == null:
		_cache_nodes()
	visible = true
	print_debug("CreditsModal: Opened.")


## Hides the modal overlay for clean reuse without leaving duplicate nodes.
func close_modal() -> void:
	if not visible:
		return
	visible = false
	print_debug("CreditsModal: Closed.")
	closed.emit()


func _cache_nodes() -> void:
	var rows_path: String = "SafeAreaLayout/CardPanel/ContentVBox/RowsContainer"
	_ogs_link_button = get_node_or_null(rows_path + "/OpenGameStackRow/InfoVBox/OgsLinkButton") as Button
	_audrain_link_button = get_node_or_null(rows_path + "/AudrainRow/InfoVBox/AudrainLinkButton") as Button
	_github_link_button = get_node_or_null(rows_path + "/GitHubRow/InfoVBox/GitHubLinkButton") as Button
	_close_button = get_node_or_null("SafeAreaLayout/CardPanel/ContentVBox/CloseButton") as Button

	if _ogs_link_button == null:
		push_error("CreditsModal: Missing OgsLinkButton node.")
	if _audrain_link_button == null:
		push_error("CreditsModal: Missing AudrainLinkButton node.")
	if _github_link_button == null:
		push_error("CreditsModal: Missing GitHubLinkButton node.")
	if _close_button == null:
		push_error("CreditsModal: Missing CloseButton node.")


func _connect_controls() -> void:
	if _ogs_link_button != null and not _ogs_link_button.pressed.is_connected(_on_ogs_link_pressed):
		_ogs_link_button.pressed.connect(_on_ogs_link_pressed)
	if _audrain_link_button != null and not _audrain_link_button.pressed.is_connected(_on_audrain_link_pressed):
		_audrain_link_button.pressed.connect(_on_audrain_link_pressed)
	if _github_link_button != null and not _github_link_button.pressed.is_connected(_on_github_link_pressed):
		_github_link_button.pressed.connect(_on_github_link_pressed)
	if _close_button != null and not _close_button.pressed.is_connected(_on_close_button_pressed):
		_close_button.pressed.connect(_on_close_button_pressed)


func _on_ogs_link_pressed() -> void:
	_open_url(OPEN_GAME_STACK_URL)


func _on_audrain_link_pressed() -> void:
	_open_url(AUDRAIN_ENTERTAINMENT_URL)


func _on_github_link_pressed() -> void:
	_open_url(GITHUB_REPO_URL)


func _on_close_button_pressed() -> void:
	close_modal()


func _open_url(url: String) -> void:
	if url.is_empty():
		push_warning("CreditsModal: Attempted to open an empty URL.")
		return
	if _url_opener.is_valid():
		_url_opener.call(url)
	else:
		var err: Error = OS.shell_open(url)
		if err != OK:
			push_warning("CreditsModal: OS.shell_open failed for '%s' (error %d)." % [url, err])
	print_debug("CreditsModal: Dispatched external link '%s'." % url)
	link_opened.emit(url)
