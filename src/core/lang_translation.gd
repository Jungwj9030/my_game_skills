class_name LangTranslation
extends Translation
## Hands Godot's own translation (Label, Button, Label3D, tooltips) to
## [method Lang.t], so a Label set to Korean shows the chosen language.
##
## Usage: [code]LangTranslation.install("en")[/code] (done by [method Lang.use]).

static var _current: LangTranslation


## Registers the translation for [param lang] and makes it Godot's locale.
static func install(lang: String) -> void:
	if _current:
		TranslationServer.remove_translation(_current)
		_current = null
	if lang != "ko":
		_current = LangTranslation.new()
		_current.locale = lang
		TranslationServer.add_translation(_current)
	TranslationServer.set_locale(lang)


func _get_message(src_message: StringName, _context: StringName) -> StringName:
	return StringName(Lang.t(String(src_message)))
