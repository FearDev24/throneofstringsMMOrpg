class_name GmAuthWindow
extends GameWindow
## Unlocks GM powers (docs/SECURITY.md). A GM account's password alone gives no power.
## - First time on a computer: "Authorize this computer": a key pair is made here (private key
##   encrypted with your passphrase) and the server accepts its public key after the 6-digit
##   code from your phone's authenticator app, or your 12 recovery words.
## - Then: passphrase + phone code -> this computer signs the server's challenge -> unlocked.

var pass_e: LineEdit
var pass2_e: LineEdit
var name_e: LineEdit
var code_e: LineEdit
var words_e: LineEdit
var status: Label
var _pending_pass := ""
var _pending_code := ""
var force_pair := false            # "Autorizar de novo": show the form, keep the current key until it succeeds

func _init(p_gc: Node) -> void:
	super(p_gc, "GM Security", Vector2(300, 250) if UiKit.text_boost == 0 else Vector2(430, 380), "admin")
	state().gm_msg.connect(_on_gm_msg)
	refresh()

func _field(ph: String, secret := false) -> LineEdit:
	var e := LineEdit.new()
	e.placeholder_text = ph
	e.secret = secret
	e.custom_minimum_size = Vector2(260, 18)
	body.add_child(e)
	return e

func refresh() -> void:
	UiKit.clear(body)
	if not force_pair and GmKeyStore.exists() and str(GmKeyStore.info().get("device", "")) != "":
		text("Desbloquear poderes de GM", 9, UiKit.C_ACCENT)
		text("Este computador está autorizado. Digite a sua frase de proteção e o código de 6 dígitos do app autenticador do celular.", 7, UiKit.C_MUTED)
		pass_e = _field("frase de proteção deste computador", true)
		code_e = _field("código do celular (6 dígitos)")
		row([UiKit.button("Desbloquear", _unlock, 110, 18)])
		text("Perdeu o acesso? Autorize de novo com o celular ou com as 12 palavras.", 7, UiKit.C_MUTED)
		row([UiKit.button("Autorizar de novo", func(): force_pair = true; refresh(), 120, 16)])
	else:
		text("Autorizar este computador como GM", 9, UiKit.C_ACCENT)
		text("Cria uma chave só deste computador (protegida pela sua frase). Confirme com o código do celular OU com as 12 palavras de recuperação.", 7, UiKit.C_MUTED)
		name_e = _field("nome deste computador (ex.: PC de casa)")
		pass_e = _field("crie uma frase de proteção (mínimo 10 caracteres)", true)
		pass2_e = _field("repita a frase", true)
		code_e = _field("código do celular (6 dígitos)")
		words_e = _field("ou as 12 palavras de recuperação")
		row([UiKit.button("Autorizar", _pair, 110, 18)])
		text("O código do celular muda a cada 30 s: digite o que está na tela agora. As 12 palavras podem ir com ou sem espaço.", 7, UiKit.C_MUTED)
		if force_pair:
			row([UiKit.button("Voltar", func(): force_pair = false; refresh(), 60, 16)])
	status = text("", 8, UiKit.C_MUTED)

func _say(t: String, bad := false) -> void:
	if status:
		status.text = t
		status.add_theme_color_override("font_color", UiKit.C_BAD if bad else UiKit.C_GOOD)

func _pair() -> void:
	var pw := pass_e.text
	if pw.length() < 10 or pw != pass2_e.text:
		_say("A frase precisa ter 10+ caracteres e ser igual nas duas vezes.", true); return
	if code_e.text.strip_edges() == "" and words_e.text.strip_edges() == "":
		_say("Digite o código do celular ou as 12 palavras.", true); return
	if words_e.text.strip_edges() != "" and RecoveryWords.normalize(words_e.text) == "":
		_say("As 12 palavras não conferem com a lista (verifique a grafia).", true); return
	if code_e.text.strip_edges() != "" and words_e.text.strip_edges() == "" and code_e.text.strip_edges().length() != 6:
		_say("O código do celular tem 6 dígitos.", true); return
	_say("Criando a chave deste computador...")
	var pub := GmKeyStore.create(pw)
	send({"t": Proto.C_GM_PAIR, "pub": pub, "name": name_e.text.strip_edges().left(40),
		"totp": code_e.text.strip_edges(), "words": words_e.text.strip_edges()})
	pass_e.text = ""; pass2_e.text = ""; words_e.text = ""

func _unlock() -> void:
	if pass_e.text == "" or code_e.text.strip_edges().length() != 6:
		_say("Digite a frase e o código de 6 dígitos.", true); return
	_pending_pass = pass_e.text
	_pending_code = code_e.text.strip_edges()
	pass_e.text = ""
	_say("Conferindo...")
	send({"t": Proto.C_GM_CHALLENGE})

func _on_gm_msg(msg: Dictionary) -> void:
	if not is_inside_tree():
		return
	if str(msg.get("t", "")) == Proto.S_GM_CHALLENGE:
		if _pending_pass == "":
			return
		var payload := "throne-of-strings-gm-unlock|" + state().account + "|" + str(msg.get("nonce", ""))
		var sig := GmKeyStore.sign(_pending_pass, payload)
		_pending_pass = ""
		if sig == "":
			_say("Frase de proteção errada.", true)
			_pending_code = ""
			return
		send({"t": Proto.C_GM_UNLOCK, "device": str(GmKeyStore.info().get("device", "")), "sig": sig, "totp": _pending_code})
		_pending_code = ""
		return
	# S_GM_RESULT
	if bool(msg.get("ok", false)):
		if msg.has("device"):
			GmKeyStore.set_device_id(str(msg["device"]))
			force_pair = false
			_say("Computador autorizado! Agora desbloqueie com a frase e um código novo.")
			refresh()
			_say("Computador autorizado! Agora desbloqueie com a frase e um código novo.")
		else:
			_say("Poderes de GM desbloqueados.")
			state().is_admin = true          # the server's self update confirms it
			var hud = gc.hud
			close()
			hud.open_window("admin")
	else:
		GmKeyStore.discard_pending()     # a failed authorization leaves the working key as it was
		_say(str(msg.get("text", "Não autorizado.")), true)
