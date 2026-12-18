class_name InventoryView
extends RefCounted
## The inventory screen (Tab, 가방·보관함·거래), drawn by [Hud] on its canvas.
## Three columns: my bag, the team's storage (usable by a storage box), and a
## teammate's bag. Clicks build moves and a trade:
## [br]- left click my item: put it in the box (by a box)
## [br]- left click a box item: take it into my bag (by a box)
## [br]- right click my item: add it to what I give
## [br]- left click a teammate's item: add it to what I ask for
## [br]- Shift: the whole stack · Enter: send (hand over, toss or offer a
##   trade) · Backspace: clear · Q: put everything in the box.
## Every change goes through [method Game.do_action], so it works online.
## The open-offer card (Y accept, N refuse) is drawn by [method draw_offer].

const ROW_H := 26.0

var game: Game
## Index of the teammate shown in the right column (-1: the nearest).
var mate := -1
## What I give / ask for in the trade being put together: {item: count}.
var give: Dictionary = {}
var ask: Dictionary = {}
var _hits: Array[Dictionary] = []


func _init(p_game: Game) -> void:
	game = p_game


## Clears the trade being put together.
func reset() -> void:
	give = {}
	ask = {}


## The teammate in the right column (the nearest standing one by default).
func target() -> Survivor:
	var p := game.player
	if mate >= 0 and mate < game.survivors.size() and game.survivors[mate] != p:
		return game.survivors[mate]
	var best: Survivor = null
	for s in game.survivors:
		if s != p and (best == null or s.plane_pos().distance_to(p.plane_pos()) < best.plane_pos().distance_to(p.plane_pos())):
			best = s
	return best


# --- input -----------------------------------------------------------------------------

## Handles [param event] while the screen is open. Returns true when used.
func input(event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).physical_keycode
		var shift := (event as InputEventKey).shift_pressed
		match k:
			KEY_ESCAPE:
				close()
				return true
			KEY_ENTER, KEY_KP_ENTER:
				send()
				return true
			KEY_BACKSPACE:
				reset()
				return true
			KEY_Q:
				game.do_action(game.player, "inv", ["put_all", "", 0, -1])
				game.sfx.play_ui("click")
				return true
		if k >= KEY_1 and k <= KEY_4 and not shift:
			_pick_mate(k - KEY_1)
			return true
		return false
	if event is InputEventMouseButton and event.pressed:
		var mb := event as InputEventMouseButton
		if mb.button_index != MOUSE_BUTTON_LEFT and mb.button_index != MOUSE_BUTTON_RIGHT:
			return false
		for h in _hits:
			if (h["rect"] as Rect2).has_point(mb.position):
				_click(h, mb.button_index == MOUSE_BUTTON_RIGHT, mb.shift_pressed)
				return true
		return true
	return false


## Closes the screen.
func close() -> void:
	game.inventory_open = false


func _pick_mate(k: int) -> void:
	var n := 0
	for s in game.survivors:
		if s == game.player:
			continue
		if n == k:
			mate = s.index
			reset()
			game.sfx.play_ui("click")
			return
		n += 1


func _click(h: Dictionary, right: bool, shift: bool) -> void:
	var item := str(h.get("item", ""))
	var p := game.player
	game.sfx.play_ui("click")
	match str(h["kind"]):
		"mine":
			if right:
				var cap := p.bag.count(item)
				give[item] = mini(int(give.get(item, 0)) + (cap if shift else _step(item)), cap)
			elif game.supplies.near_box(p):
				game.do_action(p, "inv", ["put", item, p.bag.count(item) if shift else _step(item), -1])
			else:
				var cap := p.bag.count(item)
				give[item] = mini(int(give.get(item, 0)) + (cap if shift else _step(item)), cap)
		"box":
			if game.supplies.near_box(p):
				game.do_action(p, "inv", ["take", item, game.stash.count(item) if shift else _step(item), -1])
		"theirs":
			var t := target()
			if t:
				var cap := t.bag.count(item)
				ask[item] = mini(int(ask.get(item, 0)) + (cap if shift else _step(item)), cap)
		"give_x":
			give.erase(item)
		"ask_x":
			ask.erase(item)
		"mate":
			mate = int(h["index"])
			reset()
		"send":
			send()
		"clear":
			reset()
		"put_all":
			game.do_action(p, "inv", ["put_all", "", 0, -1])
		"close":
			close()


## One click moves this many (bullets come in tens).
static func _step(item: String) -> int:
	return 10 if item == "ammo" else (5 if item == "bolts" else 1)


## Sends the trade being put together: a gift when nothing is asked.
func send() -> void:
	var t := target()
	if t == null or (SupplyShare.is_none(give) and SupplyShare.is_none(ask)):
		return
	game.do_action(game.player, "trade", [t.index, give.duplicate(), ask.duplicate()])
	reset()


# --- drawing --------------------------------------------------------------------------

## Draws the screen on [param h]'s canvas.
func draw(h: Hud, vs: Vector2) -> void:
	_hits.clear()
	var p := game.player
	var sup := game.supplies
	var w := minf(980.0, vs.x - 40.0)
	var r := Rect2((vs.x - w) * 0.5, 70, w, minf(560.0, vs.y - 150.0))
	h._panel(r, Color("8fe0c0"), 0.9)
	h._text(r.position + Vector2(16, 30), "가방 · 보관함 · 거래", 20, Color("8fe0c0"))
	h._text(r.position + Vector2(16, 30), "%s 닫기" % game.key_label("inventory"), 14, Color(1, 1, 1, 0.6), w - 32, HORIZONTAL_ALIGNMENT_RIGHT)
	var col_w := (w - 48) / 3.0
	var top := r.position.y + 52
	var x0 := r.position.x + 16
	# My bag.
	var cap_line := "내 가방  %.1f / %.0f" % [p.bag.weight(), p.bag.capacity]
	h._text(Vector2(x0, top + 16), cap_line, 16, Color.WHITE)
	h._bar(Rect2(Vector2(x0, top + 24), Vector2(col_w - 10, 5)), p.bag.ratio(),
		Color("ff7a6a") if p.bag.ratio() > 0.9 else Color("8fe0c0"))
	_rows(h, Vector2(x0, top + 40), col_w - 10, p.bag.contents(), "mine", p.bag)
	# Storage.
	var x1 := x0 + col_w + 8
	var box := sup.near_box(p)
	h._text(Vector2(x1, top + 16), "보관함 (팀 공용)", 16, Color("8fe0c0") if box else Color(1, 1, 1, 0.55))
	var where := "%s 보관함 옆: 클릭해서 넣고 빼기" % box.name if box else ("건물 안: 보관함 물건을 바로 쓴다" if sup.reaches_storage(p) else "밖: 내 가방 것만 쓸 수 있다")
	h._text(Vector2(x1, top + 32), where, 12, Color(1, 1, 1, 0.6), col_w - 10)
	_rows(h, Vector2(x1, top + 40), col_w - 10, game.stash.contents_dict(), "box", null, box == null)
	# A teammate.
	var x2 := x1 + col_w + 8
	var t := target()
	var tx := x2
	var n := 0
	for s in game.survivors:
		if s == p:
			continue
		n += 1
		var label := "%d %s" % [n, s.display_name]
		var tw := game.font.get_string_size(game.relabel(label), HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 14
		var tr := Rect2(tx, top + 2, tw, 22)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.56, 0.88, 0.75, 0.3) if s == t else Color(1, 1, 1, 0.07)
		sb.set_corner_radius_all(4)
		h._canvas.draw_style_box(sb, tr)
		h._text(tr.position + Vector2(7, 16), label, 13, Color(s.vest_color.lightened(0.3), 1.0 if s == t else 0.6))
		_hits.append({"rect": tr, "kind": "mate", "index": s.index})
		tx += tw + 4
	if t:
		var mode := sup.pass_mode(p, t)
		var d := p.plane_pos().distance_to(t.plane_pos())
		var how: String = {"hand": "가까이: 건네기·거래", "throw": "%dm: 던져 주기·거래" % int(d)}.get(mode,
			"%dm: 거래만 (주려면 가까이)" % int(d) if d <= game.balance.f("bag.trade_range", 18.0) else "%dm: 너무 멀다" % int(d))
		h._text(Vector2(x2, top + 40), "%s의 가방 %.0f/%.0f · %s" % [t.display_name, t.bag.weight(), t.bag.capacity, how], 12,
			Color(1, 1, 1, 0.7), col_w - 10)
		_rows(h, Vector2(x2, top + 50), col_w - 10, t.bag.contents(), "theirs", t.bag)
	# The trade being put together.
	var by := r.end.y - 96
	h._canvas.draw_line(Vector2(x0, by - 10), Vector2(r.end.x - 16, by - 10), Color(1, 1, 1, 0.15))
	var gx := _chips(h, Vector2(x0, by + 10), "줄 것", give, "give_x")
	_chips(h, Vector2(maxf(gx + 20, x0 + w * 0.42), by + 10), "받을 것", ask, "ask_x")
	var bx := x0
	var send_label := "보내기 (Enter)"
	if t and SupplyShare.is_none(ask) and not SupplyShare.is_none(give):
		send_label = ("건네기" if sup.pass_mode(p, t) == "hand" else "던져 주기") + " (Enter)"
	elif t and not SupplyShare.is_none(ask):
		send_label = "%s에게 거래 제안 (Enter)" % t.display_name
	for b in [[send_label, "send"], ["비우기 (Backspace)", "clear"], ["전부 보관함에 (Q)", "put_all"], ["닫기", "close"]]:
		var bw := game.font.get_string_size(game.relabel(str(b[0])), HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 22
		var br := Rect2(bx, by + 30, bw, 28)
		var on: bool = b[1] != "put_all" or box != null
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.56, 0.88, 0.75, 0.32) if (b[1] == "send" and on) else Color(1, 1, 1, 0.08 if on else 0.03)
		sb.set_corner_radius_all(5)
		h._canvas.draw_style_box(sb, br)
		h._text(br.position + Vector2(11, 19), str(b[0]), 14, Color(1, 1, 1, 0.95 if on else 0.35))
		_hits.append({"rect": br, "kind": b[1]})
		bx += bw + 8
	h._text(Vector2(x0, r.end.y - 12), "왼쪽 클릭: 보관함에 넣기·빼기 · 오른쪽 클릭: 줄 것에 담기 · 동료 물건 클릭: 받을 것에 담기 · Shift: 전부 · 1~3 동료 고르기",
		12, Color(1, 1, 1, 0.55), w - 32)
	var out := game.supplies.outgoing
	if not out.is_empty():
		var who: Survivor = game.survivors[clampi(int(out["to"]), 0, game.survivors.size() - 1)]
		h._text(Vector2(x0, by - 18), "%s의 답을 기다리는 중… (%d초)" % [who.display_name, ceili(float(out["t"]))], 13, Color("ffe28a"),
			w - 32, HORIZONTAL_ALIGNMENT_RIGHT)


## Item rows (icon, name, count, weight) from [param items]; clickable as
## [param kind] unless [param dim].
func _rows(h: Hud, at: Vector2, w: float, items: Dictionary, kind: String, bag: Bag, dim: bool = false) -> void:
	var y := at.y
	if items.is_empty():
		h._text(Vector2(at.x + 6, y + 18), "비어 있음", 14, Color(1, 1, 1, 0.4))
		return
	var bottom := game.get_viewport().get_visible_rect().size.y - 190
	for item in TeamStash.ITEMS:
		if not items.has(item):
			continue
		if y + ROW_H > bottom:
			h._text(Vector2(at.x + 6, y + 16), "…", 14, Color(1, 1, 1, 0.5))
			return
		var rr := Rect2(at.x, y, w, ROW_H - 3)
		var hover := rr.has_point(h._canvas.get_local_mouse_position()) and not dim
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1, 1, 1, 0.12 if hover else 0.04)
		sb.set_corner_radius_all(4)
		h._canvas.draw_style_box(sb, rr)
		var a := 0.45 if dim else 1.0
		h._icon(item, Vector2(at.x + 14, y + 11), 14)
		h._text(Vector2(at.x + 28, y + 17), str(Game.ITEM_NAMES.get(item, item)), 14, Color(1, 1, 1, a))
		var right := "%d" % int(items[item])
		if bag:
			right += "   %.1f" % (bag.weight_of(item) * int(items[item]))
		h._text(Vector2(at.x, y + 17), right, 14, Color(1, 1, 1, a), w - 8, HORIZONTAL_ALIGNMENT_RIGHT)
		if not dim:
			_hits.append({"rect": rr, "kind": kind, "item": item})
		y += ROW_H


## "줄 것: [탄약 10 ×] …" chips; clicking one removes it. Returns the end x.
func _chips(h: Hud, at: Vector2, title: String, d: Dictionary, kind: String) -> float:
	h._text(at, title + ":", 14, Color(1, 1, 1, 0.75))
	var x := at.x + game.font.get_string_size(game.relabel(title + ":"), HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 8
	if SupplyShare.is_none(d):
		h._text(Vector2(x, at.y), "없음", 14, Color(1, 1, 1, 0.4))
		return x + 40
	for item in d:
		var label := "%s %d ×" % [Game.ITEM_NAMES.get(item, item), int(d[item])]
		var cw := game.font.get_string_size(game.relabel(label), HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 14
		var cr := Rect2(x, at.y - 15, cw, 21)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(1, 0.88, 0.54, 0.22)
		sb.set_corner_radius_all(9)
		h._canvas.draw_style_box(sb, cr)
		h._text(cr.position + Vector2(7, 15), label, 13, Color("ffe28a"))
		_hits.append({"rect": cr, "kind": kind, "item": item})
		x += cw + 6
	return x


## The card for a trade offered to me (accept / refuse), at the top.
static func draw_offer(h: Hud, g: Game, vs: Vector2) -> void:
	var inc := g.supplies.incoming
	if inc.is_empty() or float(inc["t"]) <= 0.0:
		return
	var who: Survivor = g.survivors[clampi(int(inc["from"]), 0, g.survivors.size() - 1)]
	var get_line := Supplies._text(inc["give"])
	var pay_line := Supplies._text(inc["ask"])
	var w := 520.0
	var r := Rect2((vs.x - w) * 0.5, 120, w, 92)
	h._panel(r, Color("ffe28a"), 0.88)
	var title := "%s의 거래 제안" % who.display_name if not SupplyShare.is_none(inc["give"]) else "%s의 부탁" % who.display_name
	h._text(r.position + Vector2(16, 26), title, 17, Color("ffe28a"))
	h._text(r.position + Vector2(16, 26), "%d초" % ceili(float(inc["t"])), 13, Color(1, 1, 1, 0.6), w - 32, HORIZONTAL_ALIGNMENT_RIGHT)
	h._text(r.position + Vector2(16, 50), "받는 것: %s   ·   주는 것: %s" % [get_line, pay_line], 15, Color.WHITE, w - 32)
	var kx := r.position.x + 16
	kx += h._key(Vector2(kx, r.position.y + 80), g.key_label("trade_yes"), 13) + 6
	h._text(Vector2(kx, r.position.y + 80), "수락", 14, Color("9fe6a0"))
	kx += 50
	kx += h._key(Vector2(kx, r.position.y + 80), g.key_label("trade_no"), 13) + 6
	h._text(Vector2(kx, r.position.y + 80), "거절", 14, Color("ff9a8a"))
