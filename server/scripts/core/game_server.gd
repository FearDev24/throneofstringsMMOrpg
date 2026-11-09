class_name GameServer
extends RefCounted
## Authoritative game simulation. Independent of the network layer: ServerNet feeds it
## decoded messages and delivers whatever it pushes through `outbox`. Tests drive it
## directly with a fake clock (tick(now_ms)) and an in-memory persistence backend.
##
## This class only wires services together and routes intents; game rules live in the
## services (CombatService, PartyService, ...).

class Session extends RefCounted:
	var id := 0
	var last_register_ms := -100000   # D-082: one in-game sign-up attempt per register_interval_ms
	var address := ""
	var greeted := false
	var account := ""              # set after successful login
	var account_doc := {}
	var player: ServerPlayer = null
	var window_start_ms := 0
	var window_count := 0
	var login_failures := 0
	var gm_ok := false             # GM powers unlocked on this connection (GmSecurity)
	var last_chat_ms := 0
	var proto := 1                 # protocol version agreed in hello (2 = partial updates)
	var secure := false            # D-096: the connection runs over DTLS (ServerNet's secure link)
	var auth_busy := false         # a password check of this connection is running (HashJobs)

const ST_ANY := 0
const ST_AUTHED := 1
const ST_LOGGED := 3             # logged in: on the character list or in game
const ST_GAME := 2

var data: GameData
var cfg: Configs.ServerConfig
var log: ServerLog
var rng := RandomNumberGenerator.new()
var now_ms := 0
var unix_offset := 0
var persistence: PersistenceService
var outbox: Callable = Callable()       # func(session_id: int, msg: Dictionary)
var outbox_many: Callable = Callable()  # optional func(session_ids: Array, msg): encodes once
var disconnect_cb: Callable = Callable() # func(session_id: int)
var sessions := {}                      # session id -> Session

var world: WorldService
var interest: InterestService
var auth: AuthService
var deletion: CharacterDeletion
var renames: CharacterRename
var security: GmSecurity
var player_sessions: PlayerSessionService
var resume: ResumeService
var combat: CombatService
var targets: TargetService
var spells: SpellService
var monster_ai: MonsterAIService
var spawns: SpawnService
var loot: LootService
var hunt: HuntSessionService
var stamina: StaminaService
var skills: SkillProgressionService
var experience: ExperienceService
var training: TrainingService
var offline_training: OfflineTrainingService
var party: PartyService
var shared_xp: SharedExperienceService
var inventory: InventoryService
var equipment: EquipmentService
var storage: StorageService
var npcs: NpcService
var quests: QuestService
var bestiary: BestiaryService
var bosses: BossService
var boss_mech: BossMechanics
var dungeons: DungeonService
var forge: ForgeService
var market: MarketService
var hunting: HuntService
var daily: DailyService
var events: EventService
var achievements: AchievementService
var guilds: GuildService
var weekly: WeeklyService
var outfits: OutfitService
var cosmetics: CosmeticService
var pets: PetService
var moderation: ModerationService
var client_errors: ClientErrorService
var hash_jobs := HashJobs.new()          # password hashing off the game loop
var battle_pass: BattlePassService
var mail: AccountMail
var lfg: LfgService
var charms: CharmService
var chat: ChatService
var admin: AdminService
var tutorial: TutorialService
var tickets: TicketService
var restart: RestartService
var backups: BackupService
var metrics: MetricsService
var botwatch: BotWatch
var announce: AnnounceService
var shop: CashShopService
var friends: FriendService
var trade: TradeService
## Set by ServerHost: stops the process cleanly (the announced restart calls it at zero).
var quit_cb := Callable()
## Sends the e-mail confirmation link of a new account (WebApi.send_confirmation; set by the
## server when the website API runs). Without it, in-game sign-up on a server that needs a
## confirmed e-mail sends players to the website (D-096).
var email_confirm := Callable()          # func(account: String) -> bool
var web_payments: SpoolPayments = null    # buying Spools on the website (set with the WebApi)

var _routes := {}
var _last_tick_ms := 0
var tick_count := 0
var last_tick_cost_us := 0
## Opt-in per-step tick profile (ServerHost --perf-log): step name -> accumulated us.
var profiling := false
var profile := {}
var _prof_t := 0

func _init(p_data: GameData, p_cfg: Configs.ServerConfig, p_persistence: PersistenceService, p_log: ServerLog) -> void:
	data = p_data
	cfg = p_cfg
	persistence = p_persistence
	log = p_log
	rng.randomize()
	world = WorldService.new(self)
	interest = InterestService.new(self)
	auth = AuthService.new(self)
	deletion = CharacterDeletion.new(self)
	renames = CharacterRename.new(self)
	security = GmSecurity.new(self)
	security.reload()
	player_sessions = PlayerSessionService.new(self)
	resume = ResumeService.new(self)
	skills = SkillProgressionService.new(self)
	stamina = StaminaService.new(self)
	experience = ExperienceService.new(self)
	hunt = HuntSessionService.new(self)
	inventory = InventoryService.new(self)
	equipment = EquipmentService.new(self)
	storage = StorageService.new(self)
	targets = TargetService.new(self)
	combat = CombatService.new(self)
	spells = SpellService.new(self)
	monster_ai = MonsterAIService.new(self)
	spawns = SpawnService.new(self)
	loot = LootService.new(self)
	training = TrainingService.new(self)
	offline_training = OfflineTrainingService.new(self)
	party = PartyService.new(self)
	shared_xp = SharedExperienceService.new(self)
	npcs = NpcService.new(self)
	quests = QuestService.new(self)
	bestiary = BestiaryService.new(self)
	bosses = BossService.new(self)
	boss_mech = BossMechanics.new(self)
	dungeons = DungeonService.new(self)
	forge = ForgeService.new(self)
	market = MarketService.new(self)
	hunting = HuntService.new(self)
	daily = DailyService.new(self)
	events = EventService.new(self)
	achievements = AchievementService.new(self)
	guilds = GuildService.new(self)
	weekly = WeeklyService.new(self)
	outfits = OutfitService.new(self)
	cosmetics = CosmeticService.new(self)
	pets = PetService.new(self)
	moderation = ModerationService.new(self)
	client_errors = ClientErrorService.new(self)
	battle_pass = BattlePassService.new(self)
	mail = AccountMail.new(self)
	lfg = LfgService.new(self)
	charms = CharmService.new(self)
	chat = ChatService.new(self)
	admin = AdminService.new(self)
	tickets = TicketService.new(self)
	restart = RestartService.new(self)
	backups = BackupService.new(self)
	metrics = MetricsService.new(self)
	botwatch = BotWatch.new(self)
	announce = AnnounceService.new(self)
	shop = CashShopService.new(self)
	friends = FriendService.new(self)
	trade = TradeService.new(self)
	tutorial = TutorialService.new(self)
	world.setup()
	spawns.setup()
	_register_routes()

func unix_time() -> int:
	return int(Time.get_unix_time_from_system()) + unix_offset

# ---- output helpers -------------------------------------------------------------
func send_session(sid: int, msg: Dictionary) -> void:
	if outbox.is_valid():
		outbox.call(sid, msg)

func send(p: ServerPlayer, msg: Dictionary) -> void:
	if p != null and p.has_session():
		send_session(p.session_id, msg)

func notice(p: ServerPlayer, text: String, kind := "info") -> void:
	send(p, {"t": Proto.S_NOTICE, "text": text, "kind": kind})

func system_msg(p: ServerPlayer, text: String) -> void:
	send(p, {"t": Proto.S_MSG, "ch": "system", "from": "", "text": text})

## Same message to several players (the network layer encodes it once).
func send_many(players: Array, msg: Dictionary) -> void:
	if not outbox_many.is_valid():
		for p in players:
			send(p, msg)
		return
	var sids: Array = []
	for p in players:
		if p != null and p.has_session():
			sids.append(p.session_id)
	if not sids.is_empty():
		outbox_many.call(sids, msg)

func broadcast_map(map_id: String, msg: Dictionary, except_id := 0) -> void:
	var m := world.get_map(map_id)
	if m == null:
		return
	var to: Array = []
	for p in m.players.values():
		if p.id != except_id:
			to.append(p)
	send_many(to, msg)

## Effects go only to the players who can see them (InterestService.broadcast_fx).
func fx(map_id: String, fx_type: String, src: int, dst: int, amount := 0, extra := {}) -> void:
	var msg := {"t": Proto.S_FX, "type": fx_type, "src": src, "dst": dst, "amount": amount}
	msg.merge(extra)
	interest.broadcast_fx(map_id, msg)

func self_payload(p: ServerPlayer) -> Dictionary:
	var s := p.self_state(data, now_ms)
	s["skills"] = skills.summary(p)
	s["cooldowns"] = _cooldown_payload(p)
	s["buffs"] = _buff_payload(p)
	return s

func _cooldown_payload(p: ServerPlayer) -> Dictionary:
	var out := {}
	for k in p.cooldowns:
		var left := int(p.cooldowns[k]) - now_ms
		if left > 0:
			out[k] = left
	return out

func _buff_payload(p: ServerPlayer) -> Dictionary:
	var out := {}
	for k in p.buffs:
		var left := int(p.buffs[k]["until"]) - now_ms
		if left > 0:
			out[k] = left
	if not p.poison.is_empty():                    # a running poison shows as a status (D-089)
		out["poison"] = maxi(1, int(p.poison["next_at"]) - now_ms + int(p.poison["interval"]) * (p.poison["ticks"].size() - 1))
	return out

func inv_payload(p: ServerPlayer) -> Dictionary:
	return {"t": Proto.S_INV, "items": p.inventory.duplicate(true), "eq": p.equipment.duplicate(true),
		"gold": p.gold, "slots": inventory.slots(p), "extra": p.extra_slots,
		"bag": p.bag.duplicate(true), "bag_slots": inventory.bag_slots(p)}

func anticheat(p_or_session, what: String) -> void:
	var who := ""
	if p_or_session is ServerPlayer: who = p_or_session.name
	elif p_or_session is Session: who = "session %d" % p_or_session.id
	log.rate_limited(ServerLog.Level.WARN, who + what, "anticheat", "%s: %s" % [who, what])

# ---- connection lifecycle ---------------------------------------------------------
func on_connect(sid: int, address := "", secure := false) -> void:
	var s := Session.new()
	s.id = sid
	s.address = address
	s.secure = secure
	s.window_start_ms = now_ms
	sessions[sid] = s
	log.info("net", "connect session=%d addr=%s%s" % [sid, address, " (dtls)" if secure else ""])

func on_disconnect(sid: int) -> void:
	client_errors.forget(sid)
	var s: Session = sessions.get(sid)
	if s == null:
		return
	log.info("net", "disconnect session=%d account=%s" % [sid, s.account])
	if s.player:
		player_sessions.on_connection_lost(s.player)
	sessions.erase(sid)

func kick(sid: int, reason: String) -> void:
	send_session(sid, {"t": Proto.S_ERROR, "code": "kicked", "text": reason})
	log.warn("net", "kick session=%d: %s" % [sid, reason])
	if disconnect_cb.is_valid():
		disconnect_cb.call(sid)
	on_disconnect(sid)

# ---- intent routing -------------------------------------------------------------
func _register_routes() -> void:
	_route(Proto.C_HELLO, ST_ANY, player_sessions.handle_hello)
	_route(Proto.C_PING, ST_ANY, func(s, m): send_session(s.id, {"t": Proto.S_PONG, "c": Proto.get_int(m, "c"), "srv": now_ms}))
	_route(Proto.C_CLIENT_ERROR, ST_ANY, client_errors.handle_report)
	_route(Proto.C_REGISTER, ST_ANY, auth.handle_register)
	_route(Proto.C_LOGIN, ST_ANY, auth.handle_login)
	_route(Proto.C_GM_CHALLENGE, ST_LOGGED, security.handle_challenge)
	_route(Proto.C_GM_UNLOCK, ST_LOGGED, security.handle_unlock)
	_route(Proto.C_GM_PAIR, ST_LOGGED, security.handle_pair)
	_route(Proto.C_GM_OWNER, ST_LOGGED, security.handle_owner)
	_route(Proto.C_CREATE_CHAR, ST_AUTHED, auth.handle_create_character)
	_route(Proto.C_DELETE_CHAR, ST_AUTHED, func(s, m): deletion.handle(s, m))
	_route(Proto.C_RENAME_CHAR, ST_AUTHED, func(s, m): renames.handle(s, m))
	_route(Proto.C_ENTER, ST_AUTHED, player_sessions.handle_enter)
	_route(Proto.C_LOGOUT, ST_GAME, func(s, _m): player_sessions.request_logout(s.player))
	_route(Proto.C_MOVE, ST_GAME, func(s, m): world.set_move_dir(s.player, Proto.get_int(m, "d")))
	_route(Proto.C_TURN, ST_GAME, func(s, m): world.turn(s.player, Proto.get_int(m, "d")))
	_route(Proto.C_BOSS_LEVER, ST_GAME, func(s, m): bosses.pull(s.player, Proto.get_int(m, "obj")))
	_route(Proto.C_OBJECT_USE, ST_GAME, func(s, m): dungeons.use(s.player, Proto.get_int(m, "obj")))
	_route(Proto.C_BOSSTIARY_GET, ST_GAME, func(s, _m): bosses.send(s.player))
	_route(Proto.C_BANK_CHANGE, ST_GAME, func(s, m): npcs.change(s.player, Proto.get_int(m, "npc"), Proto.get_str(m, "coin", 20), Proto.get_bool(m, "up"), Proto.get_int(m, "count")))
	_route(Proto.C_BANK, ST_GAME, func(s, m): npcs.bank(s.player, Proto.get_int(m, "npc"), Proto.get_str(m, "op", 10), Proto.get_int(m, "amount"), Proto.get_str(m, "to", 32)))
	_route(Proto.C_OUTFIT_GET, ST_GAME, func(s, _m): outfits.send(s.player))
	_route(Proto.C_OUTFIT_SET, ST_GAME, func(s, m): outfits.set_look(s.player, m))
	_route(Proto.C_COSMETIC_GET, ST_GAME, func(s, _m): cosmetics.send(s.player))
	_route(Proto.C_COSMETIC_SET, ST_GAME, func(s, m): cosmetics.set_cosmetic(s.player, m))
	_route(Proto.C_PET_GET, ST_GAME, func(s, _m): pets.send(s.player))
	_route(Proto.C_PET_SET, ST_GAME, func(s, m): pets.set_pet(s.player, m))
	_route(Proto.C_PASS_GET, ST_GAME, func(s, _m): battle_pass.send(s.player))
	_route(Proto.C_PASS_CLAIM, ST_GAME, func(s, m): battle_pass.claim(s.player, m))
	_route(Proto.C_PASS_BUY, ST_GAME, func(s, _m): battle_pass.buy_premium(s.player))
	_route(Proto.C_LFG, ST_GAME, func(s, m): lfg.handle(s.player, m))
	_route(Proto.C_MAIL_GET, ST_GAME, func(s, _m): mail.send(s.player))
	_route(Proto.C_MAIL_CLAIM, ST_GAME, func(s, m): mail.claim(s.player, m))
	_route(Proto.C_WEEKLY_GET, ST_GAME, func(s, _m): weekly.send(s.player))
	_route(Proto.C_WEEKLY_DELIVER, ST_GAME, func(s, m): weekly.deliver(s.player, Proto.get_int(m, "npc"), Proto.get_int(m, "idx")))
	_route(Proto.C_WEEKLY_CLAIM, ST_GAME, func(s, m): weekly.claim(s.player, Proto.get_int(m, "npc")))
	_route(Proto.C_GUILD, ST_GAME, func(s, m): guilds.handle(s.player, m))
	_route(Proto.C_ACH_GET, ST_GAME, func(s, _m): achievements.send(s.player))
	_route(Proto.C_DAILY_GET, ST_GAME, func(s, _m): daily.send(s.player))
	_route(Proto.C_TICKET_GET, ST_GAME, func(s, _m): tickets.send(s.player))
	_route(Proto.C_CASH_GET, ST_GAME, func(s, _m): shop.send(s.player))
	_route(Proto.C_FRIENDS, ST_GAME, func(s, m): friends.handle(s.player, m))
	_route(Proto.C_CASH_BUY, ST_GAME, func(s, m): shop.buy(s.player, m))
	_route(Proto.C_AD_START, ST_GAME, func(s, m): shop.ad_start(s.player, m))
	_route(Proto.C_AD_DONE, ST_GAME, func(s, m): shop.ad_done(s.player, m))
	_route(Proto.C_TICKET_SEND, ST_GAME, func(s, m): tickets.submit(s.player, m))
	_route(Proto.C_DAILY_CLAIM, ST_GAME, func(s, _m): daily.claim(s.player))
	_route(Proto.C_HUNT_GET, ST_GAME, func(s, _m): hunting.send(s.player))
	_route(Proto.C_HUNT_TAKE, ST_GAME, func(s, m): hunting.take(s.player, Proto.get_int(m, "npc"), Proto.get_str(m, "task", 32)))
	_route(Proto.C_HUNT_CANCEL, ST_GAME, func(s, m): hunting.cancel(s.player, Proto.get_str(m, "task", 32)))
	_route(Proto.C_HUNT_REPORT, ST_GAME, func(s, m): hunting.report(s.player, Proto.get_int(m, "npc"), Proto.get_str(m, "task", 32)))
	_route(Proto.C_HUNT_TRAVEL, ST_GAME, func(s, m): hunting.travel(s.player, Proto.get_int(m, "npc"), Proto.get_str(m, "kind", 8), Proto.get_str(m, "dest", 32)))
	_route(Proto.C_HUNT_BUY, ST_GAME, func(s, m): hunting.buy(s.player, Proto.get_int(m, "npc"), Proto.get_str(m, "item", 40)))
	_route(Proto.C_TRADE, ST_GAME, func(s, m): trade.handle(s.player, m))
	_route(Proto.C_MARKET_OPEN, ST_GAME, func(s, _m): market.open(s.player))
	_route(Proto.C_MARKET_ITEM, ST_GAME, func(s, m): market.item_request(s.player, Proto.get_str(m, "item", 40), Proto.get_int(m, "tier")))
	_route(Proto.C_MARKET_CREATE, ST_GAME, func(s, m): market.create(s.player, Proto.get_str(m, "kind", 4), Proto.get_str(m, "item", 40), Proto.get_int(m, "tier"), Proto.get_int(m, "amount"), Proto.get_int(m, "price")))
	_route(Proto.C_MARKET_ACCEPT, ST_GAME, func(s, m): market.accept(s.player, Proto.get_int(m, "oid"), Proto.get_int(m, "amount")))
	_route(Proto.C_MARKET_CANCEL, ST_GAME, func(s, m): market.cancel(s.player, Proto.get_int(m, "oid")))
	_route(Proto.C_FORGE_OPEN, ST_GAME, func(s, m): forge.open(s.player, Proto.get_int(m, "obj")))
	_route(Proto.C_FORGE_FUSE, ST_GAME, func(s, m): forge.fuse(s.player, Proto.get_int(m, "a"), Proto.get_int(m, "b"), Proto.get_bool(m, "hs"), Proto.get_bool(m, "hp")))
	_route(Proto.C_FORGE_TRANSFER, ST_GAME, func(s, m): forge.transfer(s.player, Proto.get_int(m, "src"), Proto.get_int(m, "dst")))
	_route(Proto.C_FORGE_CONVERT, ST_GAME, func(s, m): forge.convert(s.player, Proto.get_str(m, "kind", 8)))
	_route(Proto.C_WALK_TO, ST_GAME, func(s, m): world.set_walk_to(s.player, Vector2i(Proto.get_int(m, "x", -1), Proto.get_int(m, "y", -1)), Proto.get_int(m, "r")))
	_route(Proto.C_TARGET, ST_GAME, func(s, m): targets.set_target(s.player, Proto.get_int(m, "id")))
	_route(Proto.C_FIGHT_MODE, ST_GAME, func(s, m): combat.set_fight_mode(s.player, Proto.get_str(m, "mode", 8)))
	_route(Proto.C_CAST, ST_GAME, func(s, m): spells.cast(s.player, Proto.get_str(m, "spell", 32), Proto.get_int(m, "target")))
	_route(Proto.C_USE_ITEM, ST_GAME, func(s, m): inventory.handle_use(s.player, m))
	_route(Proto.C_EQUIP, ST_GAME, func(s, m): equipment.equip(s.player, Proto.get_int(m, "inv", -1)))
	_route(Proto.C_UNEQUIP, ST_GAME, func(s, m): equipment.unequip(s.player, Proto.get_str(m, "slot", 16)))
	_route(Proto.C_INV_MOVE, ST_GAME, func(s, m): inventory.move(s.player, Proto.get_int(m, "from", -1), Proto.get_int(m, "to", -1), Proto.get_int(m, "count", 0)))
	_route(Proto.C_INV_SORT, ST_GAME, func(s, _m): inventory.sort(s.player))
	_route(Proto.C_INV_DISCARD, ST_GAME, func(s, m): inventory.discard(s.player, Proto.get_int(m, "inv"), Proto.get_int(m, "count")))
	_route(Proto.C_BAG, ST_GAME, func(s, m): inventory.handle_bag(s.player, m))
	_route(Proto.C_LOOT_FILTER, ST_GAME, func(s, m): loot.handle_filter(s.player, m))
	_route(Proto.C_USE_RUNE, ST_GAME, func(s, m): spells.use_rune(s.player, Proto.get_str(m, "item", 32), Proto.get_int(m, "target"), Vector2i(Proto.get_int(m, "x", -1), Proto.get_int(m, "y", -1))))
	_route(Proto.C_CORPSE_OPEN, ST_GAME, func(s, m): loot.open_corpse(s.player, Proto.get_int(m, "id")))
	_route(Proto.C_CORPSE_TAKE, ST_GAME, func(s, m): loot.take(s.player, Proto.get_int(m, "id"), Proto.get_int(m, "index", -1)))
	_route(Proto.C_QUICK_LOOT, ST_GAME, func(s, _m): loot.quick_loot(s.player))
	_route(Proto.C_NPC_TALK, ST_GAME, func(s, m): npcs.talk(s.player, Proto.get_int(m, "npc"), Proto.get_str(m, "topic", 32)))
	_route(Proto.C_SHOP_BUY, ST_GAME, func(s, m): npcs.buy(s.player, Proto.get_int(m, "npc"), Proto.get_str(m, "item", 32), Proto.get_int(m, "count", 1)))
	_route(Proto.C_SHOP_SELL, ST_GAME, func(s, m): npcs.sell(s.player, Proto.get_int(m, "npc"), Proto.get_str(m, "item", 32), Proto.get_int(m, "count", 1)))
	_route(Proto.C_QUEST_ACCEPT, ST_GAME, func(s, m): quests.accept(s.player, Proto.get_int(m, "npc"), Proto.get_str(m, "quest", 32)))
	_route(Proto.C_QUEST_TURN_IN, ST_GAME, func(s, m): quests.turn_in(s.player, Proto.get_int(m, "npc"), Proto.get_str(m, "quest", 32)))
	_route(Proto.C_QUEST_LOG, ST_GAME, func(s, _m): quests.send_log(s.player))
	_route(Proto.C_BESTIARY_GET, ST_GAME, func(s, _m): bestiary.send(s.player))
	_route(Proto.C_CHARM_UNLOCK, ST_GAME, func(s, m): charms.unlock(s.player, Proto.get_str(m, "charm", 32)))
	_route(Proto.C_CHARM_ASSIGN, ST_GAME, func(s, m): charms.assign(s.player, Proto.get_str(m, "charm", 32), Proto.get_str(m, "monster", 32)))
	_route(Proto.C_CHARM_REMOVE, ST_GAME, func(s, m): charms.remove(s.player, Proto.get_str(m, "charm", 32)))
	_route(Proto.C_STORAGE_OPEN, ST_GAME, func(s, m): storage.open(s.player, Proto.get_int(m, "obj")))
	_route(Proto.C_STORAGE_DEPOSIT, ST_GAME, func(s, m): storage.deposit(s.player, Proto.get_int(m, "inv", -1), Proto.get_int(m, "count", 0), Proto.get_int(m, "obj", 0)))
	_route(Proto.C_STORAGE_WITHDRAW, ST_GAME, func(s, m): storage.withdraw(s.player, Proto.get_int(m, "index", -1), Proto.get_int(m, "count", 0)))
	_route(Proto.C_TRAIN_START, ST_GAME, func(s, m): training.start(s.player, Proto.get_int(m, "obj"), Proto.get_int(m, "inv", -1)))
	_route(Proto.C_TRAIN_STOP, ST_GAME, func(s, _m): training.cancel(s.player, "stopped"))
	_route(Proto.C_OFFLINE_TRAIN, ST_GAME, func(s, m): offline_training.start(s.player, Proto.get_int(m, "obj"), Proto.get_str(m, "skill", 16)))
	_route(Proto.C_PARTY_INVITE, ST_GAME, func(s, m): party.invite(s.player, Proto.get_int(m, "id")))
	_route(Proto.C_PARTY_ACCEPT, ST_GAME, func(s, m): party.accept(s.player, Proto.get_int(m, "id")))
	_route(Proto.C_PARTY_DECLINE, ST_GAME, func(s, m): party.decline(s.player, Proto.get_int(m, "id")))
	_route(Proto.C_PARTY_LEAVE, ST_GAME, func(s, _m): party.leave(s.player))
	_route(Proto.C_PARTY_KICK, ST_GAME, func(s, m): party.kick(s.player, Proto.get_int(m, "id")))
	_route(Proto.C_PARTY_PASS, ST_GAME, func(s, m): party.pass_leadership(s.player, Proto.get_int(m, "id")))
	_route(Proto.C_PARTY_DISBAND, ST_GAME, func(s, _m): party.disband(s.player))
	_route(Proto.C_PARTY_SHARED, ST_GAME, func(s, m): shared_xp.set_enabled(s.player, Proto.get_bool(m, "on")))
	_route(Proto.C_FOLLOW, ST_GAME, func(s, m): world.set_follow(s.player, Proto.get_int(m, "id")))
	_route(Proto.C_FRIENDLY_TARGET, ST_GAME, func(s, m): targets.set_friendly_target(s.player, Proto.get_int(m, "id")))
	_route(Proto.C_CHAT, ST_GAME, func(s, m): chat.say(s, Proto.get_str(m, "ch", 12), Proto.get_str(m, "text", 200)))
	_route(Proto.C_ANALYZER_GET, ST_GAME, func(s, m): hunt.send_analyzer(s.player, Proto.get_bool(m, "party")))
	_route(Proto.C_ANALYZER_RESET, ST_GAME, func(s, m): hunt.reset(s.player, Proto.get_bool(m, "party")))
	_route(Proto.C_TUTORIAL, ST_GAME, func(s, m): tutorial.handle(s.player, m))

func _route(t: String, state: int, handler: Callable) -> void:
	_routes[t] = [state, handler]

func handle_message(sid: int, msg) -> void:
	var s: Session = sessions.get(sid)
	if s == null:
		return
	if not (msg is Dictionary) or not (msg.get("t") is String):
		anticheat(s, "malformed message")
		return
	# --- per-session rate limiting ---
	if now_ms - s.window_start_ms >= 1000:
		s.window_start_ms = now_ms
		s.window_count = 0
	s.window_count += 1
	if s.window_count > cfg.kick_msgs_per_second:
		kick(sid, "message flood")
		return
	if s.window_count > cfg.max_msgs_per_second:
		anticheat(s, "rate limited")
		return
	var r = _routes.get(msg["t"])
	if r == null:
		anticheat(s, "unknown message type '%s'" % str(msg["t"]).substr(0, 24))
		return
	var need: int = r[0]
	if need != ST_ANY and not s.greeted:
		send_session(sid, {"t": Proto.S_ERROR, "code": "hello_required", "text": "Handshake required."})
		return
	if need == ST_AUTHED and (s.account == "" or s.player != null):
		send_session(sid, {"t": Proto.S_ERROR, "code": "bad_state", "text": "Not available now."})
		return
	if need == ST_LOGGED and s.account == "":
		send_session(sid, {"t": Proto.S_ERROR, "code": "bad_state", "text": "Not logged in."})
		return
	if need == ST_GAME and s.player == null:
		send_session(sid, {"t": Proto.S_ERROR, "code": "bad_state", "text": "Not in game."})
		return
	if s.player != null:
		botwatch.on_intent(s.player, msg["t"])
	r[1].call(s, msg)

# ---- simulation -------------------------------------------------------------------
func tick(p_now_ms: int) -> void:
	var t0 := Time.get_ticks_usec()
	hash_jobs.poll()                     # logins and sign-ups whose password work is done
	var dt := p_now_ms - now_ms if tick_count > 0 else 0
	now_ms = p_now_ms
	tick_count += 1
	_prof_t = t0
	world.tick_players()
	_prof("players")
	monster_ai.tick()
	_prof("monster_ai")
	npcs.tick()
	combat.tick()
	_prof("combat")
	spells.tick_fields()
	_prof("fields")
	training.tick()
	security.tick()
	bosses.tick()
	market.tick()
	tickets.tick()                   # resolved tickets (control file)
	trade.tick()                     # safe trades: distance, leaving, expired invites
	forge.tick()                     # furious creatures
	achievements.tick()
	events.tick()                    # event reminders (D-133)
	stamina.tick(dt)
	spawns.tick()
	loot.tick()
	party.tick()
	lfg.tick()
	tutorial.tick()
	player_sessions.tick()
	restart.tick()
	backups.tick()
	_prof("other")
	world.flush()
	_prof("replication")
	last_tick_cost_us = Time.get_ticks_usec() - t0

func _prof(step: String) -> void:
	if profiling:
		var t := Time.get_ticks_usec()
		profile[step] = int(profile.get(step, 0)) + t - _prof_t
		_prof_t = t

func shutdown() -> void:
	player_sessions.save_all(true)
	log.info("core", "server shutdown complete")

## Breaks service <-> server reference cycles so everything can be freed.
func dispose() -> void:
	outbox = Callable()
	outbox_many = Callable()
	disconnect_cb = Callable()
	_routes.clear()
	sessions.clear()
	for prop in ["world", "interest", "auth", "player_sessions", "resume", "combat", "targets", "spells", "monster_ai", "spawns", "loot",
			"hunt", "stamina", "skills", "experience", "training", "offline_training", "party", "shared_xp",
			"inventory", "equipment", "storage", "npcs", "quests", "bestiary", "charms", "chat", "admin", "tutorial"]:
		set(prop, null)
