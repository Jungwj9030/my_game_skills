class_name DeathReport
extends RefCounted
## "왜 쓰러졌나": turns what was going on when a survivor went down into one
## line of cause and one tip for the next run, so a death teaches something
## (죽으면서 배운다) instead of feeling unfair. Pure rules, unit-tested.
##
## Facts: [code]by[/code] what did the last damage (a zombie type, "boss",
## "gas", "fire", "infection", "hunger"), and flags [code]night[/code],
## [code]outside[/code], [code]spotted[/code], [code]alone[/code],
## [code]breached[/code], [code]had_antidote[/code], [code]had_med[/code].
## Rules ("death_report.rules" in game_balance.json) are tried in order; the
## first whose every [code]when[/code] entry matches the facts wins. Texts use
## {killer} (the killer's name) and {killer_tip} (its codex tip).
## Returns {cause, tip}.


static func explain(facts: Dictionary, rules: Array, names: Dictionary, tips: Dictionary) -> Dictionary:
	var by := str(facts.get("by", ""))
	var killer := str(names.get(by, "좀비"))
	var killer_tip := str(tips.get(by, ""))
	for r in rules:
		if not r is Dictionary:
			continue
		if _matches(r.get("when", {}), facts):
			return {"cause": _fill(str(r.get("cause", "")), killer, killer_tip),
				"tip": _fill(str(r.get("tip", "")), killer, killer_tip)}
	return {"cause": "%s에게 쓰러졌다" % killer, "tip": killer_tip}


static func _matches(when: Dictionary, facts: Dictionary) -> bool:
	for k in when:
		var want: Variant = when[k]
		var got: Variant = facts.get(k, false if want is bool else "")
		if want is bool:
			if bool(got) != want:
				return false
		elif str(got) != str(want):
			return false
	return true


static func _fill(s: String, killer: String, killer_tip: String) -> String:
	return s.replace("{killer}", killer).replace("{killer_tip}", killer_tip)
