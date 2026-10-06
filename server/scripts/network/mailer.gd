class_name Mailer
extends RefCounted
## Sends account e-mails (address confirmation, password reset) through an HTTP e-mail API.
## docs/WEBSITE.md has the set-up for each provider.
##
##   "log"    writes the message (with its link) to the server log and keeps it in `sent`:
##            tests, local servers, and a server with no e-mail service yet.
##   "brevo"  https://api.brevo.com/v3/smtp/email   (free plan: 300 e-mails a day)
##   "resend" https://api.resend.com/emails         (free plan: 100 a day; needs your own domain)
##
## The API key is read from the STRINGS_MAIL_API_KEY environment variable so it never sits in
## the repository. Requests run on HTTPRequest nodes under `host` (ServerHost), so sending never
## blocks the game tick.

var provider := "log"
var from_email := ""
var from_name := "Strings"
var api_key := ""
var host: Node = null
var log: ServerLog
var sent: Array = []             # last messages handed over (newest last), for tests and the log provider
const KEEP_SENT := 50

func _init(p_cfg: Configs.ServerConfig, p_log: ServerLog, p_host: Node = null) -> void:
	provider = p_cfg.mail_provider
	from_email = p_cfg.mail_from
	from_name = p_cfg.mail_from_name
	api_key = OS.get_environment("STRINGS_MAIL_API_KEY")
	log = p_log
	host = p_host
	if provider != "log" and (api_key == "" or from_email == "" or host == null):
		log.warn("mail", "mail_provider=%s needs mail_from and STRINGS_MAIL_API_KEY; e-mails go to the log only" % provider)
		provider = "log"

func is_real() -> bool:
	return provider != "log"

func send(to: String, subject: String, text: String, html: String) -> void:
	var msg := {"to": to, "subject": subject, "text": text, "html": html}
	sent.append(msg)
	if sent.size() > KEEP_SENT:
		sent.pop_front()
	if provider == "log":
		log.info("mail", "(not sent, mail_provider=log) to %s: %s\n%s" % [to, subject, text])
		return
	var req := build_request(msg)
	var http := HTTPRequest.new()
	http.timeout = 20.0
	host.add_child(http)
	http.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, body: PackedByteArray):
		if result == HTTPRequest.RESULT_SUCCESS and code >= 200 and code < 300:
			log.info("mail", "sent to %s: %s" % [to, subject])
		else:
			log.error("mail", "failed to send to %s (result %d, HTTP %d): %s" % [to, result, code, body.get_string_from_utf8().left(300)])
		http.queue_free())
	var err := http.request(req.url, req.headers, HTTPClient.METHOD_POST, req.body)
	if err != OK:
		log.error("mail", "cannot start request to %s (error %d)" % [provider, err])
		http.queue_free()

## The provider's HTTP request for one message: {url, headers, body}.
func build_request(msg: Dictionary) -> Dictionary:
	match provider:
		"brevo":
			return {"url": "https://api.brevo.com/v3/smtp/email",
				"headers": PackedStringArray(["api-key: " + api_key, "Content-Type: application/json", "Accept: application/json"]),
				"body": JSON.stringify({"sender": {"email": from_email, "name": from_name},
					"to": [{"email": msg.to}], "subject": msg.subject,
					"textContent": msg.text, "htmlContent": msg.html})}
		"resend":
			return {"url": "https://api.resend.com/emails",
				"headers": PackedStringArray(["Authorization: Bearer " + api_key, "Content-Type: application/json"]),
				"body": JSON.stringify({"from": "%s <%s>" % [from_name, from_email], "to": [msg.to],
					"subject": msg.subject, "text": msg.text, "html": msg.html})}
	return {}
