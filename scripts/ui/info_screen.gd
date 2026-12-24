class_name InfoScreen
extends Screen
## "What's new" or "Roadmap" over the main menu: shows docs/CHANGELOG.md or docs/ROADMAP.md.
## The documents are written in Polish; the window title and buttons follow the chosen language.

signal closed

## Set before adding to the tree.
var roadmap := false

@onready var _title: Label = %Title
@onready var _text: RichTextLabel = %Text
@onready var _back: Button = %Back


func _ready() -> void:
	_title.text = "MENU_ROADMAP" if roadmap else "MENU_CHANGELOG"
	var bbcode := MarkdownDoc.load_bbcode(Game.ROADMAP_PATH if roadmap else Game.CHANGELOG_PATH)
	_text.text = bbcode if not bbcode.is_empty() else tr("INFO_MISSING")
	_back.pressed.connect(go_back)
	_back.grab_focus.call_deferred()


func go_back() -> void:
	closed.emit()
	queue_free()
