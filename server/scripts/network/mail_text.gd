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

## A unix time as Brasília time (UTC-3, no daylight saving since 2019): "04/11/2026 10:08".
static func brasilia(t: int) -> String:
	var d := Time.get_datetime_dict_from_unix_time(t - 3 * 3600)
	return "%02d/%02d/%04d %02d:%02d" % [d.day, d.month, d.year, d.hour, d.minute]

## The purchase receipt. `r` comes from SpoolPayments._receipt_fields (all strings, no player
## text: the pack name is the server's own).
static func receipt_text(r: Dictionary) -> String:
	var s := "Olá!\n\nA compra de Carretéis da conta \"%s\" em Strings foi aprovada. Guarde este e-mail como comprovante.\n\n" % r.account
	s += _rows_text(r)
	if r.hold_h != "":
		s += "\nPor segurança, os Carretéis da primeira compra com cartão chegam em %s horas.\n" % r.hold_h
	return s + "\n" + _rules_text(r) + "\nSua conta: %s\n\nSe você não fez esta compra, fale com a equipe pelo Discord ou por stringsmmo@gmail.com.\n" % r.link

static func receipt_html(r: Dictionary) -> String:
	var hold := "" if r.hold_h == "" else "<p style=\"color:#f2b84d\">Por segurança, os Carretéis da primeira compra com cartão chegam em %s horas.</p>" % r.hold_h
	return _layout("Comprovante de compra",
		"<p>A compra de Carretéis da conta <b>%s</b> em Strings foi aprovada. Guarde este e-mail como comprovante.</p>" % r.account
			+ _table(_receipt_rows(r)) + hold + "<p style=\"font-size:13px;color:#c2baab\">%s</p>" % _rules_text(r).replace("\n", "<br>"),
		"Ver minha conta", r.link,
		"Se você não fez esta compra, fale com a equipe pelo Discord ou por stringsmmo@gmail.com.")

static func refund_text(r: Dictionary) -> String:
	return "Olá!\n\nUm reembolso ou contestação da compra abaixo, da conta \"%s\" em Strings, foi registrado.\n\n" % r.account \
		+ _rows_text(r) + "\n" + _refund_lines(r) \
		+ "\nSua conta: %s\n" % r.link

static func refund_html(r: Dictionary) -> String:
	return _layout("Reembolso registrado",
		"<p>Um reembolso ou contestação da compra abaixo, da conta <b>%s</b> em Strings, foi registrado.</p>" % r.account
			+ _table(_receipt_rows(r)) + "<p>%s</p>" % _refund_lines(r).replace("\n", "<br>"),
		"Ver minha conta", r.link,
		"Dúvidas: fale com a equipe pelo Discord ou por stringsmmo@gmail.com.")

static func _receipt_rows(r: Dictionary) -> Array:
	var rows := [["Pacote", r.pack], ["Carretéis", r.spools], ["Valor", r.amount], ["Pagamento", r.method],
		["Data", r.date + " (Brasília)"], ["Pedido", r.order]]
	if r.mp_order != "":
		rows.append(["Pedido no Mercado Pago", r.mp_order])
	return rows

static func _rows_text(r: Dictionary) -> String:
	var s := ""
	for row in _receipt_rows(r):
		s += "%s: %s
" % row
	return s

static func _rules_text(r: Dictionary) -> String:
	return "Regras da compra aceitas (versão %s) em %s: todo reembolso ou contestação desconta os Carretéis da compra; " % [r.rules, r.agreed] \
		+ "com mais de 2 reembolsos, a compra de Carretéis é bloqueada. Termos de Uso: %s\n" % r.terms

static func _refund_lines(r: Dictionary) -> String:
	var s := "Carretéis descontados: %s. Saldo agora: %s.\nReembolsos nesta conta: %s.\n" % [r.taken, r.balance, r.refunds]
	if r.locked:
		s += "A compra de Carretéis foi bloqueada nesta conta. A equipe vai revisar.\n"
	elif int(r.refunds) >= 2:
		s += "Mais um reembolso bloqueia a compra de Carretéis, e a conta pode ser bloqueada.\n"
	return s

static func _table(rows: Array) -> String:
	var s := "<table role=\"presentation\" cellpadding=\"0\" cellspacing=\"0\" style=\"margin:12px 0;font-size:14px\">"
	for row in rows:
		s += "<tr><td style=\"padding:3px 16px 3px 0;color:#c2baab\">%s</td><td style=\"padding:3px 0;font-weight:bold\">%s</td></tr>" % row
	return s + "</table>"

static func _layout(title: String, intro: String, button: String, link: String, foot: String) -> String:
	return """<!doctype html><html lang="pt-BR"><head><meta charset="utf-8"></head><body style="margin:0;padding:24px;background:#120f17;font-family:Arial,Helvetica,sans-serif;color:#ede6d6">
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
