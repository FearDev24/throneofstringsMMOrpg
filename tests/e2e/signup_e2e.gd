extends E2EDriver
## Sign-up in the game with an e-mail, over DTLS (D-096), through the real login screen: the
## Register button, the fields typed in, Create account, the "check your e-mail" status, and a
## login that waits for the link. Run on a scratch server that needs a confirmed e-mail:
##   .\tools\e2e_run.ps1 -Data e2e_signup -Fresh -EmailConfirm -ServerExtra "--require-secure-login" `
##     -Runs "signup=dev:pw123456:Bram" -Script "res://tests/e2e/signup_e2e.gd"
## The runner logs in with --auto; this scenario goes back to the login screen first. The
## confirmation e-mail goes to the scratch server's log (no mail key on test machines).

const ACC := "fiosnovos"
const PW := "Fios-2026x"
const MAIL := "teste.fios@example.com"

func _main() -> void:
	await frames(10)
	gc.back_to_login()
	if not await wait(func(): return gc.screen is Screens.LoginScreen, 20, "login screen"):
		finish(); return
	await frames(20)
	await run()
	finish()

func _field(e: LineEdit, text: String) -> void:
	e.grab_focus()
	e.text = text
	e.text_changed.emit(text)
	await frames(2)

func run() -> void:
	var ls = gc.screen
	await shot("01_login")
	check("Register opens the sign-up fields", await press("Register") and ls.registering and ls.email.is_visible_in_tree())
	await _field(ls.account, ACC)
	await _field(ls.password, PW)
	await _field(ls.password2, PW + "!")
	await _field(ls.email, MAIL)
	await shot("02_cadastro_preenchido")
	await press("Create account")
	check("passwords that differ are caught on the client", await wait(func(): return ls.status.text.contains("passwords") or ls.status.text.contains("senhas"), 5, "mismatch status"), ls.status.text)
	await shot("03_senhas_diferentes")
	await _field(ls.password2, PW)
	await press("Create account")
	var ok := await wait(func(): return not ls.registering and ls.status.text.contains("@example.com"), 20, "account created")
	check("account created over DTLS, link sent", ok, ls.status.text)
	check("the e-mail is shown masked", ls.status.text.contains("t***s@example.com"), ls.status.text)
	check("connection secure", gc.net.secure)
	await shot("04_conta_criada")
	await _field(ls.password, PW)
	await press("Login")
	check("login waits for the confirmation link", await wait(func(): return ls.status.text.contains("onfirm"), 15, "unconfirmed status"), ls.status.text)
	await shot("05_aguardando_confirmacao")
