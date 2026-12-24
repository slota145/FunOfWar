class_name MarkdownDoc
extends RefCounted
## Turns the simple Markdown of docs/CHANGELOG.md and docs/ROADMAP.md into BBCode for a RichTextLabel,
## so the "What's new" and "Roadmap" windows show the very same files the author edits.
## Supported: "# title" (skipped: the window has its own), "## heading", "### subheading",
## An indented line continues the item above it.
## "- item", "- [ ] item", "- [x] item", **bold**, `code`, blank lines between paragraphs.

const HEADING_COLOR := "#f2c14e"
const DONE_COLOR := "#7fd36a"
const TODO_COLOR := "#b3ab8c"


## Reads a document from the game files (res://docs/... is packed into exports).
static func load_bbcode(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	return to_bbcode(FileAccess.get_file_as_string(path))


static func to_bbcode(markdown: String) -> String:
	var out: PackedStringArray = []
	for raw in markdown.replace("\r", "").split("\n"):
		var line := raw.strip_edges(false, true)
		var text := line.strip_edges()
		if line.begins_with("  ") and not text.begins_with("- ") and not out.is_empty() and out[-1].ends_with("[/indent]"):
			out[-1] = out[-1].trim_suffix("[/indent]") + " " + _inline(text) + "[/indent]"
		elif text.is_empty() or text.begins_with("# "):
			continue  # blank lines: spacing comes from the headings
		elif text.begins_with("### "):
			out.append("[b]%s[/b]" % _inline(text.substr(4)))
		elif text.begins_with("## "):
			out.append("[font_size=12] [/font_size]")  # a small gap above the heading
			out.append("[font_size=32][color=%s][b]%s[/b][/color][/font_size]" % [HEADING_COLOR, _inline(text.substr(3))])
		elif text.begins_with("- [x] ") or text.begins_with("- [X] "):
			out.append("[indent][color=%s][b]+[/b][/color] %s[/indent]" % [DONE_COLOR, _inline(text.substr(6))])
		elif text.begins_with("- [ ] "):
			out.append("[indent][color=%s]-[/color] %s[/indent]" % [TODO_COLOR, _inline(text.substr(6))])
		elif text.begins_with("- "):
			out.append("[indent]• %s[/indent]" % _inline(text.substr(2)))
		else:
			out.append(_inline(text))
	if not out.is_empty() and out[0].begins_with("[font_size=12]"):
		out.remove_at(0)
	return "\n".join(out).strip_edges()


## Inline formatting: escapes BBCode brackets, then **bold** and `code`.
static func _inline(text: String) -> String:
	var s := text.replace("[", "[lb]")
	s = _pairs(s, "**", "[b]", "[/b]")
	s = _pairs(s, "`", "[color=#e8dcb0]", "[/color]")
	return s


static func _pairs(text: String, mark: String, open: String, close: String) -> String:
	var parts := text.split(mark)
	var paired := (parts.size() - 1) - (parts.size() - 1) % 2  # a lone last mark stays as it is
	var out := parts[0]
	for i in range(1, parts.size()):
		if i <= paired:
			out += (open if i % 2 == 1 else close) + parts[i]
		else:
			out += mark + parts[i]
	return out
