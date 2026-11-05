class_name Proto
extends RefCounted
## Wire protocol: message names + codec + defensive field readers.
## Every message is a Dictionary with key "t" (type). Clients send INTENTS only.
## See docs/NETWORK_PROTOCOL.md.

## v2 (D-043): partial `ent_upd` entries and partial `self` (see docs/NETWORK_PROTOCOL.md).
## The server still accepts v1 clients (full states); `hello_ok.v` is the version in use.
const VERSION := 2
const MIN_VERSION := 1
const MAX_PACKET_BYTES := 8192

# ---- client -> server --------------------------------------------------------
const C_HELLO := "hello"
const C_REGISTER := "register"
const C_LOGIN := "login"
const C_CREATE_CHAR := "create_character"
const C_DELETE_CHAR := "delete_character"
const C_RENAME_CHAR := "rename_character"   # {name, new_name} from the character list, for Spools (D-113)   # {name, password} from the character list (D-112)
const C_ENTER := "enter_world"
const C_LOGOUT := "logout"
const C_PING := "ping"
const C_CLIENT_ERROR := "client_error"   # {m, at, cb, os}: an error on the player's client (ClientErrorService)
const C_MOVE := "move"                 # {d: Dir 0..8} (5..8 = diagonals, slower)
const C_WALK_TO := "walk_to"           # {x, y, r}: server pathfinds (tap-to-walk); r = stop range 0..3
const C_TARGET := "target"             # {id}  (0 = clear)
const C_FIGHT_MODE := "fight_mode"     # {mode: "stand"|"chase"}
const C_CAST := "cast"                 # {spell, target}
const C_USE_ITEM := "use_item"         # {inv} or {item}
const C_EQUIP := "equip"               # {inv}
const C_UNEQUIP := "unequip"           # {slot}
const C_INV_MOVE := "inv_move"         # {from, to} reorder backpack slots (drag & drop)
const C_USE_RUNE := "use_rune"         # {item, target} or {item, x, y}: throw a rune (docs/RUNES.md)
const C_INV_SORT := "inv_sort"         # {} sort the backpack (type, then name) and merge stacks
const C_INV_DISCARD := "inv_discard"   # {inv, count (0 = the whole stack)} destroy items to make room (ticket)
const C_FRIENDS := "friends"           # {op: get|add|remove, name} the friends list (docs/FRIENDS.md)
const C_BAG := "bag"                   # {op: wear|remove|put|take|discard, inv, index, count} the backpack (D-074)
const C_LOOT_FILTER := "loot_filter"   # {op: get|add|remove|mode|clear, item, mode: off|skip|only} (D-074)
const S_LOOT_FILTER := "loot_filter_s" # {mode, items, max}
const S_FRIENDS := "friends_s"         # {list: [{name, online, level, voc, gone?}], max}
const C_TRADE := "trade"               # {op: request {id} | join | offer {items: [{i, n}]} | accept | cancel} (safe trade, lot L6)
const S_TRADE := "trade_s"             # {state: invite|waiting|open|done|closed, partner, partner_id, mine{items, slots, accepted}, theirs{items, accepted}, reason}
const C_CORPSE_OPEN := "corpse_open"   # {id}
const C_CORPSE_TAKE := "corpse_take"   # {id, index}  (index -1 = everything)
const C_QUICK_LOOT := "quick_loot"
const C_NPC_TALK := "npc_talk"         # {npc, topic}
const C_SHOP_BUY := "shop_buy"         # {npc, item, count}
const C_SHOP_SELL := "shop_sell"       # {npc, item, count}
const C_QUEST_ACCEPT := "quest_accept" # {npc, quest}
const C_QUEST_TURN_IN := "quest_turn_in"
const C_QUEST_LOG := "quest_log"
const C_BESTIARY_GET := "bestiary_get"   # {} -> S_BESTIARY
const C_CHARM_UNLOCK := "charm_unlock"   # {charm} spend charm points (D-045)
const C_CHARM_ASSIGN := "charm_assign"   # {charm, monster} bind to a completed creature
const C_CHARM_REMOVE := "charm_remove"   # {charm} unbind; costs gold by level
const C_STORAGE_OPEN := "storage_open"         # {obj}
const C_STORAGE_DEPOSIT := "storage_deposit"   # {inv, count}
const C_STORAGE_WITHDRAW := "storage_withdraw" # {index, count}
const C_TRAIN_START := "train_start"   # {obj, inv}
const C_TRAIN_STOP := "train_stop"
const C_OFFLINE_TRAIN := "offline_train" # {obj, skill}
const C_PARTY_INVITE := "party_invite"   # {id}
const C_PARTY_ACCEPT := "party_accept"   # {id: inviter id}
const C_PARTY_DECLINE := "party_decline" # {id}
const C_PARTY_LEAVE := "party_leave"
const C_PARTY_KICK := "party_kick"       # {id}
const C_PARTY_PASS := "party_pass"       # {id}
const C_PARTY_DISBAND := "party_disband"
const C_PARTY_SHARED := "party_shared"   # {on: bool}
const C_LFG := "lfg"                     # {op: get|post|remove|ask|answer, goal, note, name, yes} group finder (D-117)
const C_FOLLOW := "follow"               # {id} (0 = stop)
const C_FRIENDLY_TARGET := "friendly_target" # {id}
const C_CHAT := "chat"                   # {ch, text}
const C_ANALYZER_GET := "analyzer_get"   # {party: bool}
const C_ANALYZER_RESET := "analyzer_reset"
const C_TUTORIAL := "tutorial"           # {op: "skip" | "restart" | "tip", id?} (docs/ONBOARDING.md)

# ---- server -> client --------------------------------------------------------
const S_HELLO_OK := "hello_ok"
const S_ERROR := "error"
const S_REGISTER_OK := "register_ok"
const C_BOSS_LEVER := "boss_lever"       # {obj} pull a boss lever (standing on its first plate)
const C_BOSSTIARY_GET := "bosstiary_get" # {} -> S_BOSSTIARY
const S_BOSSTIARY := "bosstiary"         # {entries: [{id, seen, kills, bonus, next, cooldown, map, hp}], stages}
const C_FORGE_OPEN := "forge_open"       # {obj} open the Weaver's Anvil -> S_FORGE
const C_OBJECT_USE := "obj_use"          # {obj} use a dungeon object: sign, altar, mechanism, seal, gate, portal (D-084)
const S_READ := "read"                   # {title, text} what a sign, book or tablet says
const S_DUNGEON := "dungeon"             # {map, lit: [object ids]} dungeon objects open/lit for this character
const C_FORGE_FUSE := "forge_fuse"       # {a, b, hs, hp} backpack indexes; hs/hp = spend a loom heart for success/protection
const C_FORGE_TRANSFER := "forge_transfer" # {src, dst} backpack indexes
const C_FORGE_CONVERT := "forge_convert" # {kind: knots|heart|cap}
const S_FORGE := "forge"                 # {threads, cap, max_cap, result}
const C_MARKET_OPEN := "market_open"     # {} at a depot -> S_MARKET
const C_MARKET_ITEM := "market_item"     # {item, tier} -> S_MARKET_ITEM
const C_MARKET_CREATE := "market_create" # {kind: sell|buy, item, tier, amount, price}
const C_MARKET_ACCEPT := "market_accept" # {oid, amount}
const C_MARKET_CANCEL := "market_cancel" # {oid}
const S_MARKET := "market"               # {gold, listed, depot, mine, history, fee, days}
const S_MARKET_ITEM := "market_item_s"   # {item, tier, sells, buys, stats, depot}
const C_HUNT_GET := "hunt_get"           # {} -> S_HUNT (hunting tasks, rank, shop, perks)
const C_HUNT_TAKE := "hunt_take"         # {npc, task} next to a Huntmaster
const C_HUNT_CANCEL := "hunt_cancel"     # {task}
const C_HUNT_REPORT := "hunt_report"     # {npc, task} next to a Huntmaster
const C_HUNT_BUY := "hunt_buy"           # {npc, item} rank shop
const C_HUNT_TRAVEL := "hunt_travel"     # {npc, kind: trail|lever, dest} lodge shortcuts (D-062)
const S_HUNT := "hunt"                   # {points, rank, title, next, ranks, tasks, max_active, shop, perks, gold}
const C_BANK_CHANGE := "bank_change"     # {npc, coin, up, count} change coins at a banker (count 0 = all)
const C_BANK := "bank"                   # {npc, op: deposit|withdraw|transfer, amount (0 = all), to} at a banker
const C_DAILY_GET := "daily_get"         # {} -> S_DAILY
const C_DAILY_CLAIM := "daily_claim"     # {} open today's chest
const S_DAILY := "daily"                 # {can_claim, day, streak, days}
const C_ACH_GET := "ach_get"             # {} -> S_ACH
const S_ACH := "ach"                     # {points, list: [{id, name, text, points, done, at, progress, goal, secret}]}
const C_GUILD := "guild"                 # {op: get|create|invite|accept|decline|leave|kick|promote|demote|pass|disband|motd, name, target, gid, text}
const S_GUILD := "guild_s"               # {invites, cost, level, guild?: {id, name, motd, rank, members, invited}}
const C_WEEKLY_GET := "weekly_get"       # {} -> S_WEEKLY
const C_WEEKLY_DELIVER := "weekly_deliver" # {npc, idx} bring the items of a delivery task
const C_WEEKLY_CLAIM := "weekly_claim"   # {npc} open the weekly chest
const S_WEEKLY := "weekly"               # {tasks, chest, reward, chest_items, chest_points, ends_in}
const C_OUTFIT_GET := "outfit_get"       # {} -> S_OUTFITS
const C_OUTFIT_SET := "outfit_set"       # {o, a, c: [primary, secondary]} wear a look (docs/OUTFITS.md)
const S_OUTFITS := "outfits"             # {owned: {outfit: addons}, look: {o, a, c}}
const C_COSMETIC_GET := "cosmetic_get"   # {} -> S_COSMETICS
const C_COSMETIC_SET := "cosmetic_set"   # {id} equip a cosmetic effect ("" = none; D-092)
const S_COSMETICS := "cosmetics"         # {owned: [id], equipped: id, lab: bool}
const C_PET_GET := "pet_get"             # {} -> S_PETS
const C_PET_SET := "pet_set"             # {id} the pet that follows the character ("" = none; D-094)
const S_PETS := "pets"                   # {owned: [id], equipped: id}
const C_PASS_GET := "pass_get"           # {} -> S_PASS
const C_PASS_CLAIM := "pass_claim"       # {reward, choice} claim a battle pass reward (D-094)
const C_PASS_BUY := "pass_buy"           # {} the premium track of the running season, for this character (D-118)
const C_MAIL_GET := "mail_get"           # {} the account's Mail (D-116)
const C_MAIL_CLAIM := "mail_claim"       # {id, choice} claim a Mail reward, once (D-116)
const S_MAIL_BOX := "mail_box"           # {messages: [{id, title, body, character, choices, fixed, claimed_at, claimed_by, choice}]}
const S_PASS := "pass"                   # {season, name, ends, open, missions: [{id, done, of}], rewards: [{id, choices, ready, claimed}]}
const C_TICKET_GET := "ticket_get"     # {} -> S_TICKET (docs/TICKETS.md)
const C_TICKET_SEND := "ticket_send"   # {kind: suggestion|complaint|bug, text}
const S_TICKET := "ticket"             # {mine: [{at, kind, text, status}], min, max, per_day}
const S_RESTART := "restart"         # {left: seconds (-1 = cancelled), reason} announced restart (docs/RESTART.md)
const C_CASH_GET := "cash_get"         # {} -> S_CASH (docs/STORE.md)
const C_CASH_BUY := "cash_buy"         # {product, skill?}
const C_AD_START := "ad_start"         # {reward, skill?} -> S_AD (a sponsor break)
const C_AD_DONE := "ad_done"           # {token} after the break
const S_CASH := "cash"                 # {spools, premium_until, now, products, ads, ads_left, ad_seconds, benefits, skills, currency}
const S_AD := "ad"                     # {token, seconds, reward}
const C_TURN := "turn"                  # {d: 1-4} face a direction without moving (Shift + direction; waves go that way)
const C_GM_CHALLENGE := "gm_challenge"   # {} -> S_GM_CHALLENGE (GM accounts only, docs/SECURITY.md)
const C_GM_UNLOCK := "gm_unlock"         # {device, sig (base64 of the signed challenge), totp}
const C_GM_PAIR := "gm_pair"             # {pub (PEM public key), name, totp | words}
const S_GM_CHALLENGE := "gm_challenge"   # {nonce}
const S_GM_RESULT := "gm_result"         # {ok, text, device?}
const C_GM_OWNER := "gm_owner"           # owner only: {op: list | grant {name, minutes, totp} | revoke {name} | revoke_device {id} | rotate {totp | words}}
const S_GM_OWNER := "gm_owner"           # {ok, text, grants: [{name, account, left}], new_secret?, new_words? (rotate, shown once)}
const S_LOGIN_OK := "login_ok"
const S_CHAR_LIST := "char_list"
const S_ENTER_OK := "enter_ok"
const S_MAP_ENTER := "map_enter"
const S_ENT_ADD := "ent_add"
const S_ENT_UPD := "ent_upd"
const S_ENT_RM := "ent_rm"
const S_SELF := "self"
const S_INV := "inv"
const S_FX := "fx"
const S_MSG := "msg"
const S_NOTICE := "notice"
const S_TARGET := "target"
const S_FOLLOW := "follow"
const S_CORPSE := "corpse"
const S_NPC := "npc"
const S_QUESTS := "quests"
const S_BESTIARY := "bestiary"          # {entries: [{id, kills, stages, stage, charms}], charm_points, charms?: {unlocked, assigned, remove_cost}}
const S_STORAGE := "storage"
const S_TRAINING := "training"
const S_PARTY := "party"
const S_PARTY_LIST := "party_list"
const S_LFG := "lfg_board"               # {listings, goals, mine, asks} the group board (D-117)
const S_LFG_ASK := "lfg_ask"             # {name, level, voc} someone asks to join your group (D-117)
const S_PARTY_INVITE := "party_invite"
const S_ANALYZER := "analyzer"
const S_OFFLINE_REPORT := "offline_report"
const S_LOGGED_OUT := "logged_out"
const S_PONG := "pong"
const S_DEATH := "death"
const S_TUTORIAL := "tutorial"           # {step, index, count, done, skipped, tips: [ids]}

static func encode(msg: Dictionary) -> PackedByteArray:
	return var_to_bytes(msg)

## Returns a Dictionary or null. Never decodes Objects (bytes_to_var refuses them).
static func decode(bytes: PackedByteArray):
	if bytes.is_empty() or bytes.size() > MAX_PACKET_BYTES * 16:
		return null
	var v = bytes_to_var(bytes)
	if v is Dictionary and v.has("t") and v["t"] is String:
		return v
	return null

# ---- defensive readers (server never trusts types sent by clients) -----------
static func get_str(msg: Dictionary, key: String, max_len := 64) -> String:
	var v = msg.get(key, "")
	if not (v is String):
		return ""
	return v.substr(0, max_len)

static func get_int(msg: Dictionary, key: String, default := 0) -> int:
	var v = msg.get(key, default)
	if v is int:
		return v
	if v is float and is_finite(v):
		return int(v)
	return default

static func get_bool(msg: Dictionary, key: String, default := false) -> bool:
	var v = msg.get(key, default)
	if v is bool:
		return v
	return default
