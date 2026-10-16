class_name TradeWindow
extends GameWindow
## Safe trade (lot L6, docs/tibia_reference). The server decides everything (TradeService); this
## window shows the invite, both offers and both accepts. Tap an item of your backpack to add it
## (the amount box picks how many of a stack; 0 = the whole stack), tap it in your offer to take
## it back. Any change clears both accepts; the swap happens only when both accept.

var amount: SpinBox

func _init(p_gc: Node) -> void:
	super(p_gc, "Trade", Vector2(320, 360) if UiKit.text_boost == 0 else Vector2(440, 500), "trade")
	refresh()

func on_state_changed(w: String) -> void:
	if w in ["trade", "inv"]:
		refresh()

func _t() -> Dictionary:
	return state().trade

func _send_offer(slots: Array) -> void:
	send({"t": Proto.C_TRADE, "op": "offer", "items": slots})

func _my_slots() -> Array:
	var mine: Dictionary = _t().get("mine", {})
	var out: Array = []
	var idx: Array = mine.get("slots", [])
	var items: Array = mine.get("items", [])
	for k in idx.size():
		out.append({"i": int(idx[k]), "n": int(items[k].get("n", 1)) if k < items.size() else 1})
	return out

func refresh() -> void:
	UiKit.clear(body)
	var t := _t()
	if t.is_empty():
		text("No trade.", 8, UiKit.C_MUTED)
		return
	var partner := str(t.get("partner", ""))
	var st := str(t.get("state", ""))
	if st == "invite":
		text("%s wants to trade with you." % partner, 9, UiKit.C_ACCENT)
		var jb := UiKit.button("Trade", func(): send({"t": Proto.C_TRADE, "op": "join"}), 70, 18)
		jb.name = "TradeJoin"
		var db := UiKit.button("Decline", func(): send({"t": Proto.C_TRADE, "op": "cancel"}), 70, 18)
		db.name = "TradeDecline"
		row([jb, db])
		return
	if st == "waiting":
		text("Waiting for %s to answer..." % partner, 8, UiKit.C_MUTED)
		body.add_child(UiKit.button("Cancel", func(): send({"t": Proto.C_TRADE, "op": "cancel"}), 70, 18))
		return
	var mine: Dictionary = t.get("mine", {})
	var theirs: Dictionary = t.get("theirs", {})
	text("Trading with %s" % partner, 9, UiKit.C_ACCENT)
	_offer_block("Your offer", mine, true)
	_offer_block("%s offers" % partner, theirs, false)
	# your backpack: tap to add
	text("Your backpack (tap to offer)", 8, UiKit.C_MUTED)
	var ar := HBoxContainer.new()
	ar.add_child(UiKit.label("Amount (0 = all)", 7, UiKit.C_MUTED))
	amount = SpinBox.new()
	amount.name = "TradeAmount"
	amount.min_value = 0
	amount.max_value = 100
	amount.value = 0
	amount.custom_minimum_size = Vector2(56, 16)
	ar.add_child(amount)
	body.add_child(ar)
	var grid := GridContainer.new()
	grid.columns = 7
	grid.add_theme_constant_override("h_separation", 1)
	grid.add_theme_constant_override("v_separation", 1)
	var offered := {}
	for e in _my_slots():
		offered[int(e["i"])] = true
	var items: Array = state().inv.get("items", [])
	for i in items.size():
		var c := ItemSlot.new(items[i], "trade_inv", i)
		c.name = "TradeInv_%d" % i
		c.selected = offered.has(i)
		var idx: int = i
		c.tapped.connect(func(_c): _add(idx))
		grid.add_child(c)
	body.add_child(grid)
	var acc := UiKit.button("Accept", func(): send({"t": Proto.C_TRADE, "op": "accept"}), 80, 20)
	acc.name = "TradeAccept"
	acc.disabled = bool(mine.get("accepted", false))
	row([acc, UiKit.button("Cancel", func(): send({"t": Proto.C_TRADE, "op": "cancel"}), 70, 20)])
	text("Both must accept. Any change to an offer clears both accepts.", 7, UiKit.C_MUTED)

func _offer_block(title: String, o: Dictionary, mine: bool) -> void:
	var accepted := bool(o.get("accepted", false))
	var head := UiKit.label("%s%s" % [Lang.t(title), ("  ✓ " + Lang.t("accepted")) if accepted else ""], 8, UiKit.C_GOOD if accepted else UiKit.C_TEXT)
	head.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	body.add_child(head)
	var h := HFlowContainer.new()
	h.add_theme_constant_override("h_separation", 2)
	var items: Array = o.get("items", [])
	if items.is_empty():
		h.add_child(UiKit.label("nothing yet", 7, UiKit.C_MUTED))
	for k in items.size():
		var e: Dictionary = items[k]
		var c := ItemSlot.new({"id": str(e["id"]), "count": int(e["n"]), "tier": int(e.get("tier", 0))}, "trade_offer", k)
		c.name = ("TradeMine_%d" if mine else "TradeTheirs_%d") % k
		if mine:
			var kk: int = k
			c.tapped.connect(func(_c): _remove(kk))
		h.add_child(c)
	body.add_child(h)

func _add(i: int) -> void:
	var slots := _my_slots()
	for e in slots:
		if int(e["i"]) == i:
			return
	var n := int(amount.value) if amount else 0
	var items: Array = state().inv.get("items", [])
	var have := int(items[i].get("count", 1)) if i < items.size() else 1
	slots.append({"i": i, "n": have if n <= 0 else mini(n, have)})
	_send_offer(slots)

func _remove(k: int) -> void:
	var slots := _my_slots()
	if k < slots.size():
		slots.remove_at(k)
	_send_offer(slots)

func close() -> void:
	if not _t().is_empty():
		send({"t": Proto.C_TRADE, "op": "cancel"})       # closing the window cancels the trade
	super.close()
