extends RefCounted

const KNOWS_MENU := 1
const KNOWS_REST := 2
const DISABLED := 4
const SAVED_FLAGS := KNOWS_MENU | KNOWS_REST | DISABLED
const REST_THRESHOLD := 75.0

var flags: int = 0
var needs_bundles: bool = false


func menu_opened(missing_bundles: bool) -> void:
	flags |= KNOWS_MENU
	needs_bundles = needs_bundles or missing_bundles


func rest_completed() -> void:
	flags |= KNOWS_REST
	needs_bundles = false


func set_enabled(enabled: bool) -> void:
	if enabled:
		flags &= ~DISABLED
	else:
		flags |= DISABLED


func is_enabled() -> bool:
	return (flags & DISABLED) == 0


func message(energy: float, resting: bool, has_wood: bool, has_bundle: bool, follow_controls: bool) -> String:
	if not is_enabled():
		return ""
	if (flags & KNOWS_REST) == 0 and energy <= REST_THRESHOLD and not resting:
		return TranslationServer.translate("guide.rest")
	if needs_bundles and has_bundle:
		needs_bundles = false
	if needs_bundles:
		if follow_controls:
			return TranslationServer.translate("guide.tie" if has_wood else "guide.gather_wood")
		return TranslationServer.translate("guide.tie_inspector" if has_wood else "guide.gather_wood_inspector")
	if (flags & KNOWS_MENU) == 0:
		if not follow_controls:
			return TranslationServer.translate("guide.enter")
		return TranslationServer.translate("guide.controls")
	return ""
