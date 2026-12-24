extends "res://tests/test_base.gd"
## "What's new" and "Roadmap" documents: Markdown to BBCode, and the real files are in the game.


func run() -> void:
	var b := MarkdownDoc.to_bbcode("# Title\n\nIntro text\n\n## M0 – Start\n\n- [x] done\n- [ ] todo\n- plain\n")
	check(not b.contains("Title"), "document title skipped")
	check(b.begins_with("Intro text"), "paragraph kept")
	check(b.contains("[b]M0 – Start[/b]"), "heading in bold")
	check(b.contains("[b]+[/b][/color] done"), "done item marked")
	check(b.contains("[/color] todo"), "todo item listed")
	check(b.contains("• plain"), "plain item listed")
	check(MarkdownDoc.to_bbcode("a **bold** and `code`") == "a [b]bold[/b] and [color=#e8dcb0]code[/color]",
		"bold and code")
	check(MarkdownDoc.to_bbcode("- one\n  two\n- three") == "[indent]• one two[/indent]\n[indent]• three[/indent]",
		"wrapped item joined")
	check(MarkdownDoc.to_bbcode("lonely ** mark") == "lonely ** mark", "unpaired mark kept")
	check(MarkdownDoc.to_bbcode("[url=x]hi[/url]") == "[lb]url=x]hi[lb]/url]", "BBCode in the text escaped")
	check(MarkdownDoc.to_bbcode("line\r\nnext") == "line\nnext", "Windows line ends")

	var roadmap := MarkdownDoc.load_bbcode("res://docs/ROADMAP.md")
	check(roadmap.contains("M0") and roadmap.contains("M1"), "roadmap file readable in the game")
	var changelog := MarkdownDoc.load_bbcode("res://docs/CHANGELOG.md")
	var version := str(ProjectSettings.get_setting("application/config/version"))
	check(changelog.contains(version), "changelog describes the current version %s" % version)
	check(MarkdownDoc.load_bbcode("res://docs/missing.md") == "", "missing file gives empty text")
