class_name AnnounceService
extends RefCounted
## Announcements in the players' Discord channel (docs/DISCORD.md): a new version, an update
## restart, a boss defeated, a level milestone, and GM posts (/discord). They go to the webhook
## in the STRINGS_ANNOUNCE_WEBHOOK environment variable (/etc/strings/announce.env on the VM,
## never in the repository). Without it they are only logged and kept in `sent` (tests,
## local servers). Mentions are switched off, so no post can ping @everyone.
## Staff alerts (refunds and chargebacks of Spools purchases, D-108) go to a private staff
## channel: STRINGS_STAFF_WEBHOOK, never the players' channel.

const BOSS_COOLDOWN_MS := 30 * 60000      # the same boss is announced at most every 30 min
const KEEP_SENT := 50

var gs: GameServer
var webhook := ""
var staff_webhook := ""
var staff_sent: Array = []
var host: Node = null                    # ServerHost: HTTP requests run as its children
var sent: Array = []
var _boss_last := {}

func _init(p_gs: GameServer) -> void:
	gs = p_gs
	webhook = OS.get_environment("STRINGS_ANNOUNCE_WEBHOOK").strip_edges()
	if webhook != "" and not webhook.begins_with("https://discord.com/api/webhooks/") \
			and not webhook.begins_with("http://127.0.0.1"):
		gs.log.warn("announce", "STRINGS_ANNOUNCE_WEBHOOK is not a Discord webhook; announcements go to the log only")
		webhook = ""
	staff_webhook = OS.get_environment("STRINGS_STAFF_WEBHOOK").strip_edges()
	if staff_webhook != "" and not staff_webhook.begins_with("https://discord.com/api/webhooks/"):
		gs.log.warn("announce", "STRINGS_STAFF_WEBHOOK is not a Discord webhook; staff alerts go to the log only")
		staff_webhook = ""

func post(text: String) -> void:
	text = text.left(1900)
	sent.append(text)
	if sent.size() > KEEP_SENT:
		sent.pop_front()
	_send(webhook, text)

## A private alert for the team (never the players' channel).
func post_staff(text: String) -> void:
	text = text.left(1900)
	staff_sent.append(text)
	if staff_sent.size() > KEEP_SENT:
		staff_sent.pop_front()
	gs.log.warn("staff", text)
	_send(staff_webhook, text)

func _send(url: String, text: String) -> void:
	if url == "" or host == null:
		gs.log.info("announce", "(not sent, no webhook) %s" % text)
		return
	var target := url
	var http := HTTPRequest.new()
	http.timeout = 15.0
	host.add_child(http)
	http.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, body: PackedByteArray):
		if result != HTTPRequest.RESULT_SUCCESS or code < 200 or code >= 300:
			gs.log.error("announce", "Discord post failed (result %d, HTTP %d): %s" % [result, code, body.get_string_from_utf8().left(200)])
		http.queue_free())
	var body := JSON.stringify({"content": text, "username": Fe4rConst.GAME_NAME, "allowed_mentions": {"parse": []}})
	if http.request(target, PackedStringArray(["Content-Type: application/json"]), HTTPClient.METHOD_POST, body) != OK:
		gs.log.error("announce", "cannot start the Discord request")
		http.queue_free()

## Server start: a new client release is announced once (the build is remembered in the data).
func on_start() -> void:
	var doc = gs.persistence.backend.load_doc("security", "announce")
	if not (doc is Dictionary):
		doc = {}
	var last := int(doc.get("build", 0))
	if last >= Fe4rConst.CLIENT_BUILD:
		return
	doc["build"] = Fe4rConst.CLIENT_BUILD
	gs.persistence.backend.save_doc("security", "announce", doc)
	if last == 0:
		return                               # first run with announcements: nothing new to say
	post(":thread: **%s versão %d** está no ar! Baixe a nova versão em %s" % [Fe4rConst.GAME_NAME, Fe4rConst.CLIENT_BUILD, Fe4rConst.DOWNLOAD_URL])

func on_restart(seconds: int, why: String) -> void:
	if why == "server_save":
		return                               # the daily save is routine: not worth a post
	post(":warning: O servidor vai reiniciar em **%d min** para uma atualização. Seu progresso é salvo." % maxi(1, int(round(seconds / 60.0))))

func on_boss_killed(boss_name: String, boss_id: String, players: Array) -> void:
	if players.is_empty():
		return
	if gs.now_ms - int(_boss_last.get(boss_id, -BOSS_COOLDOWN_MS * 2)) < BOSS_COOLDOWN_MS:
		return
	_boss_last[boss_id] = gs.now_ms
	var names: Array = players.slice(0, 5)
	var who := ", ".join(PackedStringArray(names.map(func(n): return "**%s**" % n)))
	if players.size() > 5:
		who += " e mais %d" % (players.size() - 5)
	post(":crossed_swords: %s %s **%s**!" % [who, "derrotou" if players.size() == 1 else "derrotaram", boss_name])

func on_level(p: ServerPlayer) -> void:
	if p.level in gs.cfg.announce_levels:
		post(":star: **%s** (%s) alcançou o **nível %d**!" % [p.name, str(p.vocation_id).capitalize(), p.level])
