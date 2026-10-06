class_name MailText
extends RefCounted
## Texts of the account e-mails (Brazilian Portuguese, like the site). Every message has a
## plain-text and an HTML version; the HTML uses inline styles only, as mail clients require.
## Account names are [a-z0-9_] and links are built by WebApi, so nothing here needs escaping.

static func confirm_text(acc: String, link: String) -> String:
	return "Olá!\n\nPara confirmar o e-mail da conta \"%s\" em Strings, abra o link abaixo:\n\n%s\n\n" % [acc, link] \
		+ "O link vale por 48 horas. Com o e-mail confirmado, você pode recuperar a senha se esquecer.\n\n" \
		+ "Se você não criou esta conta, ignore esta mensagem.\n"

static func confirm_html(acc: String, link: String) -> String:
	return _layout("Confirme seu e-mail",
		"<p>Para confirmar o e-mail da conta <b>%s</b> em Strings, clique no botão:</p>" % acc,
		"Confirmar e-mail", link,
		"O link vale por 48 horas. Com o e-mail confirmado, você pode recuperar a senha se esquecer.<br>Se você não criou esta conta, ignore esta mensagem.")

static func reset_text(acc: String, link: String) -> String:
	return "Olá!\n\nAlguém pediu para redefinir a senha da conta \"%s\" em Strings. Para escolher uma nova senha, abra o link:\n\n%s\n\n" % [acc, link] \
		+ "O link vale por 1 hora e só pode ser usado uma vez.\n\n" \
		+ "Se não foi você, ignore esta mensagem: sua senha continua a mesma.\n"

static func reset_html(acc: String, link: String) -> String:
	return _layout("Redefinir sua senha",
		"<p>Alguém pediu para redefinir a senha da conta <b>%s</b> em Strings. Para escolher uma nova senha, clique no botão:</p>" % acc,
		"Escolher nova senha", link,
		"O link vale por 1 hora e só pode ser usado uma vez.<br>Se não foi você, ignore esta mensagem: sua senha continua a mesma.")

static func _layout(title: String, intro: String, button: String, link: String, foot: String) -> String:
	return """<!doctype html><html lang="pt-BR"><body style="margin:0;padding:24px;background:#120f17;font-family:Arial,Helvetica,sans-serif;color:#ede6d6">
<table role="presentation" width="100%%" cellpadding="0" cellspacing="0"><tr><td align="center">
<table role="presentation" width="520" cellpadding="0" cellspacing="0" style="max-width:520px;background:#241f2b;border:2px solid #a88045">
<tr><td style="padding:24px 28px">
<p style="margin:0 0 4px;font-size:22px;font-weight:bold;color:#f2b84d">Strings</p>
<h1 style="margin:0 0 16px;font-size:18px;color:#d9a066">%s</h1>
<div style="font-size:15px;line-height:1.5">%s</div>
<p style="margin:22px 0"><a href="%s" style="display:inline-block;padding:12px 22px;background:#f2b84d;color:#1b1209;font-weight:bold;text-decoration:none;border:2px solid #fbe2a4">%s</a></p>
<p style="font-size:13px;color:#c2baab;line-height:1.5">Se o botão não funcionar, copie este endereço no navegador:<br><a href="%s" style="color:#f2b84d;word-break:break-all">%s</a></p>
<p style="font-size:13px;color:#c2baab;line-height:1.5;margin-top:18px">%s</p>
</td></tr></table></td></tr></table></body></html>""" % [title, intro, link, button, link, link, foot]
