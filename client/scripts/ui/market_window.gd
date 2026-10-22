class_name MarketWindow
extends GameWindow
## Player market (docs/MARKET.md, D-057), opened from a depot. Browse what is on offer,
## open an item to see its sell and buy offers and statistics, accept part or all of an
## offer, or create your own (items come from the depot, bought items arrive there).
## The server checks everything again: this window only sends the player's choices.

var tab := "browse"                  # browse | mine | history
var search := ""
var amount_txt := "1"
var price_txt := ""
var _fee_label: Label

func _init(p_gc: Node) -> void:
	super(p_gc, "Market", Vector2(330, 300) if UiKit.text_boost == 0 else Vector2(420, 420), "market")
	state().market = {}                  # a fresh answer each time it opens (at a depot or not)
	send({"t": Proto.C_MARKET_OPEN})
	refresh()

func on_state_changed(w: String) -> void:
	if w in ["market", "market_item"]:
		refresh()

func _gd() -> GameData:
	return GameData.get_instance()

func refresh() -> void:
	UiKit.clear(body)
	var m: Dictionary = state().market
	if m.is_empty():
		text("Loading...", 8, UiKit.C_MUTED)
		return
	if bool(m.get("away", false)):
		# opened away from a depot: say where it works (UI audit 2026-10-21)
		text("The market opens at a depot.", 9, UiKit.C_ACCENT)
		text("Stand next to a depot chest (Hollowmere has one in the depot hall), open it and choose Market.", 8, UiKit.C_TEXT)
		auto_height = true                   # a short message: no big empty window
		call_deferred("fit_to_content")
		return
	var fee: Array = m.get("fee", [0.02, 20, 1000000])
	text("Gold %s (+%s bank)   ·   fee %d%% (%s-%s gold), not returned   ·   offers last %d days" % [UiKit.fmt_num(int(m.get("gold", 0))), UiKit.fmt_num(int(state().me.get("bank", 0))),
		int(round(float(fee[0]) * 100)), UiKit.fmt_num(int(fee[1])), UiKit.fmt_num(int(fee[2])), int(m.get("days", 30))], 7, UiKit.C_MUTED)
	var tabs: Array = []
	for t in [["browse", "Browse"], ["mine", "My offers (%d)" % m.get("mine", []).size()], ["history", "History"]]:
		var id: String = t[0]
		tabs.append(UiKit.tab(t[1], tab == id, func(): tab = id; state().market_item = {}; refresh()))
	flow(tabs)
	match tab:
		"browse":
			if not state().market_item.is_empty():
				_item_view(state().market_item)
			else:
				_browse(m)
		"mine": _mine(m)
		"history": _history(m)

func _open_item(id: String, tier: int) -> void:
	amount_txt = "1"
	price_txt = ""
	send({"t": Proto.C_MARKET_ITEM, "item": id, "tier": tier})

func _icon(id: String, tier: int) -> ItemSlot:
	return ItemSlot.big({"id": id, "count": 1, "tier": tier} if tier > 0 else {"id": id, "count": 1}, "market")

func _label_of(id: String, tier: int) -> String:
	var d := _gd().item(id)
	return (d.name if d else id) + ("  T%d" % tier if tier > 0 else "")

# ---- browse --------------------------------------------------------------------------------
func _browse(m: Dictionary) -> void:
	var le := LineEdit.new()
	le.placeholder_text = "Search an item..."
	le.text = search
	le.add_theme_font_size_override("font_size", UiKit.tsz(8))
	le.text_submitted.connect(func(t): search = t.strip_edges(); refresh())
	row([le, UiKit.button("Search", func(): search = le.text.strip_edges(); refresh(), 50, 15)])
	le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if search != "":
		var n := 0
		var q := search.to_lower()
		var ids: Array = _gd().items.keys()
		ids.sort()
		for iid in ids:
			var d: Defs.ItemDefinition = _gd().items[iid]
			if d.type == "quest" or d.training != null or not d.name.to_lower().contains(q):
				continue
			n += 1
			if n > 30:
				break
			_row_item(str(iid), 0, "", m)
		if n == 0:
			text("No item with that name can be traded.", 7, UiKit.C_MUTED)
		return
	text("On the market", 8, UiKit.C_ACCENT)
	var listed: Array = m.get("listed", [])
	if listed.is_empty():
		text("Nothing is on offer yet. Create the first offer from an item in your depot.", 7, UiKit.C_MUTED)
	for e in listed:
		var parts: PackedStringArray = []
		if int(e["sells"]) > 0:
			parts.append("%d for sale from %s" % [int(e["sells"]), UiKit.fmt_num(int(e["low_sell"]))])
		if int(e["buys"]) > 0:
			parts.append("%d wanted up to %s" % [int(e["buys"]), UiKit.fmt_num(int(e["high_buy"]))])
		_row_item(str(e["item"]), int(e["tier"]), "  ·  ".join(parts), m)
	var depot: Dictionary = m.get("depot", {})
	if not depot.is_empty():
		text("In your depot", 8, UiKit.C_ACCENT)
		var keys: Array = depot.keys()
		keys.sort()
		for k in keys:
			var id := str(k).get_slice("/", 0)
			var t := int(str(k).get_slice("/", 1))
			_row_item(id, t, "you have %d" % int(depot[k]), m)

func _row_item(id: String, tier: int, info: String, _m: Dictionary) -> void:
	var vb := UiKit.vbox([UiKit.label(_label_of(id, tier), 8)])
	if info != "":
		vb.add_child(UiKit.label(info, 7, UiKit.C_MUTED))
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row([_icon(id, tier), vb, UiKit.button("Open", func(): _open_item(id, tier), 40, 15)])

# ---- one item: its offers, statistics, and a new offer --------------------------------------
func _item_view(it: Dictionary) -> void:
	var id := str(it["item"])
	var tier := int(it.get("tier", 0))
	var d := _gd().item(id)
	var top := ForgeRules.max_tier(d, _gd().forge_cfg)
	var head := UiKit.vbox([UiKit.label(_label_of(id, tier), 9, UiKit.C_ACCENT),
		UiKit.label("In your depot: %d" % int(it.get("depot", 0)), 7, UiKit.C_MUTED)])
	head.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row([_icon(id, tier), head, UiKit.button("< Back", func(): state().market_item = {}; refresh(), 44, 15)])
	if top > 0:
		var tiers: Array = [UiKit.label("Tier", 7, UiKit.C_MUTED)]
		for t in top + 1:
			var tt: int = t
			tiers.append(UiKit.button(("[%d]" if tt == tier else "%d") % tt, func(): _open_item(id, tt), 20, 14))
		row(tiers)
	var st: Dictionary = it.get("stats", {})
	if int(st.get("sold", 0)) > 0:
		text("Last 30 days: %d sold, average %s (%s - %s)" % [int(st["sold"]), UiKit.fmt_num(int(st["avg"])), UiKit.fmt_num(int(st["min"])), UiKit.fmt_num(int(st["max"]))], 7, UiKit.C_TEXT)
	else:
		text("No trades in the last 30 days.", 7, UiKit.C_MUTED)
	var am := LineEdit.new()
	am.text = amount_txt
	am.custom_minimum_size.x = 46
	am.add_theme_font_size_override("font_size", UiKit.tsz(8))
	am.text_changed.connect(func(t): amount_txt = t; _update_fee())
	var pr := LineEdit.new()
	pr.text = price_txt
	pr.placeholder_text = "price each"
	pr.custom_minimum_size.x = 76
	pr.add_theme_font_size_override("font_size", UiKit.tsz(8))
	pr.text_changed.connect(func(t): price_txt = t; _update_fee())
	row([UiKit.label("Amount", 7), am, UiKit.label("Price", 7), pr])
	_fee_label = text("", 7, UiKit.C_MUTED)
	_update_fee()
	row([UiKit.button("Create sell offer", func(): _create("sell", id, tier), 100, 15),
		UiKit.button("Create buy offer", func(): _create("buy", id, tier), 100, 15)])
	_offers("Sell offers (you buy)", it.get("sells", []), "Buy")
	_offers("Buy offers (you sell)", it.get("buys", []), "Sell")

func _update_fee() -> void:
	if _fee_label == null or not is_instance_valid(_fee_label):
		return
	var a := maxi(0, int(amount_txt))
	var p := maxi(0, int(price_txt))
	if a <= 0 or p <= 0:
		_fee_label.text = "Set an amount and a price per item to create an offer."
		return
	var fee: Array = state().market.get("fee", [0.02, 20, 1000000])
	var f := clampi(int(ceil(a * p * float(fee[0]))), int(fee[1]), int(fee[2]))
	_fee_label.text = "Total %s gold  ·  fee %s gold" % [UiKit.fmt_num(a * p), UiKit.fmt_num(f)]

func _create(kind: String, id: String, tier: int) -> void:
	send({"t": Proto.C_MARKET_CREATE, "kind": kind, "item": id, "tier": tier, "amount": int(amount_txt), "price": int(price_txt)})

func _offers(title: String, list: Array, verb: String) -> void:
	text(title, 8, UiKit.C_ACCENT)
	if list.is_empty():
		text("None.", 7, UiKit.C_MUTED)
		return
	var me := str(state().me.get("name", ""))
	for o in list:
		var oid := int(o["oid"])
		var l := UiKit.label("%d x %s gold  ·  %s" % [int(o["amount"]), UiKit.fmt_num(int(o["price"])), str(o["owner"])], 7)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var acts: Array = [l]
		if str(o["owner"]) != me:
			acts.append(UiKit.button("%s %s" % [verb, amount_txt], func(): send({"t": Proto.C_MARKET_ACCEPT, "oid": oid, "amount": int(amount_txt)}), 52, 14))
			acts.append(UiKit.button("All", func(): send({"t": Proto.C_MARKET_ACCEPT, "oid": oid, "amount": int(o["amount"])}), 26, 14))
		else:
			acts.append(UiKit.label("yours", 7, UiKit.C_MUTED))
		row(acts)

# ---- the player's offers and history -------------------------------------------------------
func _mine(m: Dictionary) -> void:
	var mine: Array = m.get("mine", [])
	if mine.is_empty():
		text("You have no offers. Open an item and create a sell or buy offer.", 7, UiKit.C_MUTED)
	var now := int(Time.get_unix_time_from_system())
	for o in mine:
		var oid := int(o["oid"])
		var days := maxi(0, (int(o["expires"]) - now + 86399) / 86400)
		var vb := UiKit.vbox([UiKit.label("%s  %s" % ["Selling" if str(o["kind"]) == "sell" else "Buying", _label_of(str(o["item"]), int(o["tier"]))], 8),
			UiKit.label("%d x %s gold  ·  %d days left" % [int(o["amount"]), UiKit.fmt_num(int(o["price"])), days], 7, UiKit.C_MUTED)])
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row([_icon(str(o["item"]), int(o["tier"])), vb, UiKit.button("Cancel", func(): send({"t": Proto.C_MARKET_CANCEL, "oid": oid}), 44, 15)])
	text("Cancelling gives back the items (to the depot) or the gold. The fee is kept.", 7, UiKit.C_MUTED)

func _history(m: Dictionary) -> void:
	var h: Array = m.get("history", [])
	if h.is_empty():
		text("No market activity yet.", 7, UiKit.C_MUTED)
		return
	for i in range(h.size() - 1, -1, -1):
		var e: Array = h[i]
		var dt := Time.get_datetime_dict_from_unix_time(int(e[0]))
		text("%02d/%02d %02d:%02d  %s" % [int(dt["day"]), int(dt["month"]), int(dt["hour"]), int(dt["minute"]), str(e[1])], 7)
