class_name AdminWindow
extends GameWindow
## GM panel (admin accounts on a dev server only): the owner's tool for testing.
## Powers: toggles for the GM powers (god, all spells, no cooldowns, ghost, speed).
## Teleport: every map with its entrance, each creature spawn, bosses, NPCs and portals,
## built from the game data, so new maps and spawns show up here without code.
## Create: give items / summon creatures from lists. Commands: every chat command with
## what it does, to consult or run with one click.
## Everything here only sends chat commands; the server checks that you are an admin.

const TABS := [["powers", "Poderes"], ["teleport", "Teleporte"], ["create", "Criar"], ["commands", "Comandos"]]

## [command, what it does, runs directly (no arguments needed)]
const COMMANDS := [
	["/god [on|off]", "Modo deus: não recebe dano, vida e mana infinitas, magias sem custo.", false],
	["/allspells [on|off]", "Todas as magias e runas de todas as classes, sem limite de nível, magic level ou vocação.", false],
	["/nocd [on|off]", "Sem cooldown e sem exhaust.", false],
	["/ghost [on|off]", "Invisível para os monstros: eles não atacam nem perseguem.", false],
	["/speed <x>", "Velocidade de andar (0.25 a 4; 1 = normal).", false],
	["/full", "Enche vida e mana e zera os cooldowns.", true],
	["/pos", "Mostra o mapa e a posição atual.", true],
	["/tp <mapa> [x y]", "Vai para um mapa (na entrada, ou em x y).", false],
	["/goto <x y [mapa]>", "Vai para uma posição (no mapa atual se não disser o mapa).", false],
	["/goto <jogador>", "Vai até um jogador.", false],
	["/tpto <jogador>", "Vai até um jogador (igual ao /goto).", false],
	["/a <n>", "Pula n SQMs para onde o personagem olha (atravessa paredes).", false],
	["/t", "Volta para o templo (entrada da cidade).", true],
	["/c <jogador>", "Traz um jogador até você.", false],
	["/spawn <monstro> [n]", "Cria monstros ao seu lado (até 20).", false],
	["/kill [raio]", "Mata o alvo; com raio, todos os monstros em volta (dá XP e loot).", false],
	["/clean", "Remove todos os corpos do mapa.", true],
	["/respawn", "Faz os monstros do mapa renascerem agora.", true],
	["/freeze", "Congela ou descongela a IA dos monstros.", true],
	["/spawninfo", "Informações dos spawns do mapa.", true],
	["/give <item> [n] [tier]", "Cria um item na mochila (com tier, se der).", false],
	["/fury", "Deixa a criatura do seu alvo enfurecida (nome vermelho).", false],
	["/threads <n>", "Define seus fios de alma (Bigorna do Tecelão).", false],
	["/dailyreset", "Libera o baú diário de hoje de novo (testes).", false],
	["/outfit <id|all>", "Libera um outfit com os dois addons (testes).", false],
	["/weeklyreset", "Gera um quadro semanal novo (testes).", false],
	["/huntpts <n>", "Define seus pontos da Cabana dos Caçadores (rank).", false],
	["/gold <n>", "Recebe ouro.", false],
	["/xp <n>", "Recebe experiência.", false],
	["/level <n>", "Muda o nível.", false],
	["/skill <skill> <nível>", "Muda um skill (sword, axe, club, distance, shielding, magic...).", false],
	["/heal", "Enche a vida.", true],
	["/mana", "Enche a mana.", true],
	["/stamina <min>", "Muda a stamina.", false],
	["/offline <min>", "Simula tempo de treino offline no próximo login.", false],
	["/quest <id> [done|reset]", "Completa ou reinicia uma missão.", false],
	["/bestiary <monstro|all>", "Completa o bestiário de uma criatura (ou de todas).", false],
	["/charmpts <n>", "Recebe charm points.", false],
	["/charmluck", "Faz os charms dispararem sempre (teste).", true],
	["/bosscd", "Zera os seus cooldowns de alavanca de chefe (teste).", true],
	["/bossskill <habilidade>", "O chefe mais próximo usa essa habilidade em você (executioner, charge, rupture, shout, call_of_war, last_call).", true],
	["/bosshp <porcentagem>", "Põe o chefe mais próximo nessa porcentagem de vida (testar as fases).", true],
	["/partytest <jogador>", "Forma party com um jogador na hora.", false],
	["/resetanalyzer", "Zera o Hunt Analyzer.", true],
	["/who", "Lista os jogadores online.", true],
	["/bc <texto>", "Mensagem para todos os jogadores.", false],
	["/kick <jogador>", "Desconecta um jogador.", false],
	["/save", "Salva todos os jogadores agora.", true],
	["/net", "Estatísticas de rede do servidor.", true],
	["/help", "Lista curta de todos os comandos no chat.", true],
]

var tab := "powers"
var map_sel := ""
var create_kind := "item"
var filter := ""

## Owner tab state (the new phone key and words are shown once, then forgotten)
var grant_list: Array = []
var device_list: Array = []
var owner_note := ""
var shown_secret := ""
var shown_words := ""

func _init(p_gc: Node) -> void:
	super(p_gc, "GM Panel", Vector2(330, 300) if UiKit.text_boost == 0 else Vector2(460, 440), "admin")
	state().gm_msg.connect(_on_gm_msg)
	map_sel = str(state().me.get("map", "town"))
	refresh()

func on_state_changed(w: String) -> void:
	if w == "self" and tab == "powers":
		refresh()

func run(cmd: String) -> void:
	send({"t": Proto.C_CHAT, "ch": "local", "text": cmd})

func refresh() -> void:
	UiKit.clear(body)
	var bar := HFlowContainer.new()
	bar.add_theme_constant_override("h_separation", 2)
	bar.custom_minimum_size.x = custom_minimum_size.x - 20
	var tabs: Array = TABS.duplicate()
	if state().gm_on("owner"):
		tabs.append(["owner", "Dono"])
	for t in tabs:
		var id: String = t[0]
		var b := UiKit.button(t[1], func():
			tab = id; filter = ""
			if id == "owner":
				send({"t": Proto.C_GM_OWNER, "op": "list"})
			refresh(), 0, 15)
		if id == tab:
			b.add_theme_color_override("font_color", UiKit.C_ACCENT)
		bar.add_child(b)
	body.add_child(bar)
	if not state().is_admin:
		text("Only game masters can use this panel.", 8, UiKit.C_BAD)
		return
	match tab:
		"powers": _powers()
		"teleport": _teleport()
		"create": _create()
		"commands": _commands()
		"owner": _owner()

func _powers() -> void:
	var me := state().me
	text("%s  ·  %s %d, %d" % [str(me.get("name", "")), str(me.get("map", "")), int(me.get("x", 0)), int(me.get("y", 0))], 8, UiKit.C_ACCENT)
	for p in [["god", "/god", "Modo deus (sem dano, vida e mana infinitas)"],
			["all", "/allspells", "Todas as magias e runas de todas as classes"],
			["nocd", "/nocd", "Sem cooldown / exhaust"],
			["ghost", "/ghost", "Invisível para monstros"]]:
		var on := state().gm_on(p[0])
		var b := UiKit.button("%s  %s" % ["[ON] " if on else "[off]", p[2]], func(): run(p[1]), 300, 18)
		b.add_theme_color_override("font_color", UiKit.C_GOOD if on else UiKit.C_MUTED)
		body.add_child(b)
	var spd := float(state().me.get("gm", {}).get("speed", 1.0)) if state().me.get("gm") is Dictionary else 1.0
	var sp: Array = [UiKit.label("Velocidade x%.2f" % spd, 8)]
	for x in [0.5, 1.0, 1.5, 2.0, 3.0]:
		sp.append(UiKit.button("x%s" % str(x), func(): run("/speed %s" % str(x)), 34, 16))
	row(sp)
	row([UiKit.button("Encher vida/mana", func(): run("/full"), 110, 16),
		UiKit.button("Templo", func(): run("/t"), 60, 16),
		UiKit.button("Salvar", func(): run("/save"), 60, 16)])
	row([UiKit.button("Matar alvo", func(): run("/kill"), 80, 16),
		UiKit.button("Matar em volta (5)", func(): run("/kill 5"), 120, 16),
		UiKit.button("Limpar corpos", func(): run("/clean"), 90, 16)])
	row([UiKit.button("Zerar cooldown de chefes", func(): run("/bosscd"), 170, 16)])
	row([UiKit.button("Congelar IA", func(): run("/freeze"), 90, 16),
		UiKit.button("Respawn", func(): run("/respawn"), 70, 16),
		UiKit.button("Posição", func(): run("/pos"), 70, 16)])
	text("Comando secreto que mostra o botão GM (fica só neste computador):", 7, UiKit.C_MUTED)
	var ne := LineEdit.new()
	ne.placeholder_text = "novo comando secreto (ex.: /minhapalavra)"
	ne.secret = true
	ne.custom_minimum_size = Vector2(200, 16)
	var st := UiKit.label("", 7, UiKit.C_GOOD)
	row([ne, UiKit.button("Salvar", func():
		if ne.text.strip_edges().length() < 6:
			st.text = "Use 6+ caracteres."
			return
		gc.hud.set_gm_reveal(ne.text)
		ne.text = ""
		st.text = "Comando secreto trocado.", 60, 16)])
	body.add_child(st)

## Every teleport target of a map: entrance, creature spawns (bosses marked), NPCs, portals.
static func destinations(m: Defs.MapDefinition) -> Array:
	var gd := GameData.get_instance()
	var out: Array = [["Entrada", m.spawn_point]]
	for s in m.spawns:
		var md = gd.monsters.get(s.monster)
		var nm: String = md.name if md else s.monster
		var boss: bool = md != null and md.is_boss
		out.append([("CHEFE: " if boss else "") + "%s x%d" % [nm, s.count], s.center])
	for n in m.npcs:
		var nd = gd.npcs.get(str(n.get("def", ""))) if gd.get("npcs") is Dictionary else null
		var pos = n.get("pos", [0, 0])
		out.append(["NPC " + (nd.name if nd else str(n.get("def", ""))), Vector2i(int(pos[0]), int(pos[1]) + 1)])
	for b in gd.bosses_cfg.get("bosses", []):          # boss rooms are entered by their lever
		if str(b.get("lever_map", "")) == m.id and not bool(b.get("closed", false)):
			var bm = gd.monsters.get(str(b["id"]))
			var s0 = b["slots"][0]
			out.append(["CHEFE: %s (alavanca, placa 1)" % (bm.name if bm else str(b["id"])), Vector2i(int(s0[0]), int(s0[1]))])
	for t in m.teleports:
		var tp = t.get("pos", [0, 0])
		out.append(["Portal para %s" % str(t.get("to_map", "")), Vector2i(int(tp[0]), int(tp[1]))])
	return out

func _teleport() -> void:
	var gd := GameData.get_instance()
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 2)
	flow.add_theme_constant_override("v_separation", 2)
	flow.custom_minimum_size.x = custom_minimum_size.x - 20
	var ids: Array = gd.maps.keys()
	ids.sort()
	for mid in ids:
		var m: Defs.MapDefinition = gd.maps[mid]
		var b := UiKit.button(m.name if m.name != "" else mid, func(): map_sel = mid; refresh(), 0, 15)
		if mid == map_sel:
			b.add_theme_color_override("font_color", UiKit.C_ACCENT)
		flow.add_child(b)
	body.add_child(flow)
	var sel: Defs.MapDefinition = gd.maps.get(map_sel)
	if sel == null:
		return
	text("%s (%s, %dx%d)" % [sel.name, sel.area_type, sel.width, sel.height], 8, UiKit.C_ACCENT)
	for d in destinations(sel):
		var at: Vector2i = d[1]
		var cmd := "/tp %s %d %d" % [sel.id, at.x, at.y]
		var b := UiKit.button("%s   (%d, %d)" % [d[0], at.x, at.y], func(): run(cmd), 300, 15)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if str(d[0]).begins_with("CHEFE"):
			b.add_theme_color_override("font_color", UiKit.C_BAD)
		body.add_child(b)

func _create() -> void:
	var gd := GameData.get_instance()
	row([UiKit.button("Itens", func(): create_kind = "item"; refresh(), 60, 15),
		UiKit.button("Monstros", func(): create_kind = "monster"; refresh(), 70, 15),
		UiKit.button("+10000 gold", func(): run("/gold 10000"), 80, 15)])
	var le := LineEdit.new()
	le.placeholder_text = "filtrar..."
	le.text = filter
	le.custom_minimum_size = Vector2(200, 16)
	le.text_changed.connect(func(t): filter = t.to_lower(); _fill_create())
	body.add_child(le)
	var list := VBoxContainer.new()
	list.name = "CreateList"
	body.add_child(list)
	_fill_create()

func _fill_create() -> void:
	var list := body.get_node_or_null("CreateList")
	if list == null:
		return
	UiKit.clear(list)
	var gd := GameData.get_instance()
	var shown := 0
	if create_kind == "item":
		var ids: Array = gd.items.keys()
		ids.sort()
		for iid in ids:
			var it: Defs.ItemDefinition = gd.items[iid]
			if filter != "" and not (iid.contains(filter) or it.name.to_lower().contains(filter)):
				continue
			var ic := ItemSlot.new({"id": iid, "count": 1}, "gm")      # pixel-perfect, with the item card on hover
			var nl := UiKit.label("%s  (%s)" % [it.name, it.rarity], 7, ItemSlot.RARITY_COL[maxi(0, ItemSlot.RARITY.find(it.rarity))])
			nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var n := 100 if it.stackable else 1
			var h := HBoxContainer.new()
			for c in [ic, nl, UiKit.button("+1", func(): run("/give %s 1" % iid), 26, 14),
					UiKit.button("+%d" % n, func(): run("/give %s %d" % [iid, n]), 34, 14)]:
				h.add_child(c)
			list.add_child(h)
			shown += 1
			if shown >= 80:
				break
	else:
		var mids: Array = gd.monsters.keys()
		mids.sort()
		for mid in mids:
			var md = gd.monsters[mid]
			if filter != "" and not (mid.contains(filter) or md.name.to_lower().contains(filter)):
				continue
			var nl := UiKit.label("%s  (HP %d%s)" % [md.name, md.hp, ", chefe" if md.is_boss else ""], 7, UiKit.C_BAD if md.is_boss else UiKit.C_TEXT)
			nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var h := HBoxContainer.new()
			for c in [nl, UiKit.button("x1", func(): run("/spawn %s 1" % mid), 26, 14),
					UiKit.button("x5", func(): run("/spawn %s 5" % mid), 26, 14)]:
				h.add_child(c)
			list.add_child(h)

func _commands() -> void:
	text("Clique em ▶ para executar (comandos sem argumentos) ou em ✎ para escrever no chat.", 7, UiKit.C_MUTED)
	for c in COMMANDS:
		var cmd: String = c[0]
		var direct: bool = c[2]
		var nl := UiKit.label(cmd, 8, UiKit.C_ACCENT)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var b: Button
		if direct:
			b = UiKit.button("▶", func(): run(cmd), 22, 14)
		else:
			var base := cmd.split(" ")[0] + " "
			b = UiKit.button("✎", func(): gc.hud.chat.prefill(base), 22, 14)
		row([nl, b])
		var d := text("    " + str(c[1]), 7, UiKit.C_TEXT)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

# ---- owner (only the owner's unlocked session; the server checks every request) -----------
func _on_gm_msg(msg: Dictionary) -> void:
	if str(msg.get("t", "")) != Proto.S_GM_OWNER or not is_inside_tree():
		return
	grant_list = msg.get("grants", grant_list)
	device_list = msg.get("devices", device_list)
	owner_note = str(msg.get("text", ""))
	if msg.has("new_secret"):
		shown_secret = str(msg["new_secret"])
		shown_words = str(msg["new_words"])
	if tab == "owner":
		refresh()

func _owner() -> void:
	if shown_secret != "":
		text("NOVA CHAVE DO CELULAR E NOVAS 12 PALAVRAS (mostradas só agora):", 8, UiKit.C_BAD)
		text("1) No autenticador, apague a entrada antiga e adicione esta chave (baseada no tempo):", 7, UiKit.C_MUTED)
		var groups: PackedStringArray = []
		for i in range(0, shown_secret.length(), 4):
			groups.append(shown_secret.substr(i, 4))
		text(" ".join(groups), 9, UiKit.C_ACCENT)
		text("2) Escreva as 12 palavras no papel:", 7, UiKit.C_MUTED)
		var ws := shown_words.split(" ")
		var line := ""
		for i in ws.size():
			line += "%d. %s   " % [i + 1, ws[i]]
			if i % 4 == 3:
				text(line, 8, UiKit.C_TEXT)
				line = ""
		row([UiKit.button("Já anotei tudo (apagar da tela)", func():
			shown_secret = ""; shown_words = ""; refresh(), 220, 18)])
		return
	text("Só a sua conta vê esta aba. Tudo aqui pede um código NOVO do seu celular.", 7, UiKit.C_MUTED)
	text("Dar GM a um personagem", 9, UiKit.C_ACCENT)
	var name_e := LineEdit.new()
	name_e.placeholder_text = "nome do personagem"
	name_e.custom_minimum_size = Vector2(200, 16)
	body.add_child(name_e)
	var code_e := LineEdit.new()
	code_e.placeholder_text = "código do celular (6 dígitos)"
	code_e.custom_minimum_size = Vector2(200, 16)
	body.add_child(code_e)
	var durs: Array = [UiKit.label("Por:", 8)]
	for d in [[60, "1 hora"], [360, "6 horas"], [1440, "1 dia"], [10080, "7 dias"], [43200, "30 dias"]]:
		var mins: int = d[0]
		durs.append(UiKit.button(d[1], func():
			send({"t": Proto.C_GM_OWNER, "op": "grant", "name": name_e.text.strip_edges(), "minutes": mins, "totp": code_e.text.strip_edges()}), 0, 16))
	row(durs)
	if owner_note != "":
		text(owner_note, 8, UiKit.C_GOOD)
	text("GMs ativos", 9, UiKit.C_ACCENT)
	if grant_list.is_empty():
		text("Nenhum.", 7, UiKit.C_MUTED)
	for g in grant_list:
		var left := int(g.get("left", 0))
		var gname := str(g.get("name", ""))
		var lbl := UiKit.label("%s  (conta %s) — falta %s" % [gname, str(g.get("account", "")), _left(left)], 8)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row([lbl, UiKit.button("Revogar", func(): send({"t": Proto.C_GM_OWNER, "op": "revoke", "name": gname}), 60, 15)])
	text("Seus computadores autorizados", 9, UiKit.C_ACCENT)
	var mine := str(GmKeyStore.info().get("device", ""))
	for dv in device_list:
		var did := str(dv.get("id", ""))
		var dl := UiKit.label("%s%s" % [str(dv.get("name", "")), "  (este)" if did == mine else ""], 8)
		dl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row([dl, UiKit.button("Remover", func(): send({"t": Proto.C_GM_OWNER, "op": "revoke_device", "id": did}), 60, 15)])
	text("Trocar a chave do celular e as 12 palavras", 9, UiKit.C_ACCENT)
	text("Use se perder o celular ou desconfiar de algo. Pede o código atual OU as 12 palavras.", 7, UiKit.C_MUTED)
	var rc := LineEdit.new()
	rc.placeholder_text = "código atual do celular"
	rc.custom_minimum_size = Vector2(200, 16)
	body.add_child(rc)
	var rw := LineEdit.new()
	rw.placeholder_text = "ou as 12 palavras"
	rw.secret = true
	rw.custom_minimum_size = Vector2(200, 16)
	body.add_child(rw)
	row([UiKit.button("Gerar nova chave e novas palavras", func():
		send({"t": Proto.C_GM_OWNER, "op": "rotate", "totp": rc.text.strip_edges(), "words": rw.text.strip_edges()})
		rw.text = "", 230, 16)])

static func _left(sec: int) -> String:
	if sec >= 86400:
		return "%d d %d h" % [sec / 86400, (sec % 86400) / 3600]
	if sec >= 3600:
		return "%d h %d min" % [sec / 3600, (sec % 3600) / 60]
	return "%d min" % maxi(1, sec / 60)
