class_name Fe4rConst
extends RefCounted
## Engine-level constants shared by client and server.
## Gameplay/balance numbers do NOT belong here — they live in resources/data/*.json.

const GAME_NAME := "Strings"
const TILE_SIZE := 16
const VIRTUAL_W := 640
const VIRTUAL_H := 360
const DEFAULT_PORT := 7878
## The public server and its website (docs/WEBSITE.md). Exported builds (APK, Windows) offer
## this server on the login screen; running from the editor offers this machine instead.
const PUBLIC_HOST := "stringsmmo.duckdns.org"
const SITE_URL := "https://stringsmmo.duckdns.org"
const DOWNLOAD_URL := SITE_URL + "/#baixar"
const ACCOUNT_URL := SITE_URL + "/conta.html#carreteis"      # sign in there to buy Spools (PC Store, D-103)
## The players' Discord server (login / lobby button and the website).
const DISCORD_URL := "https://discord.gg/M8xWqWCbnh"
## Client release number (docs/WEBSITE.md, "Client builds"). Raise it by one for every APK /
## Windows release; the server tells older clients a new version is out. Clients that send no
## number are build 1 (the first public download).
const CLIENT_BUILD := 35

static func default_host() -> String:
	return PUBLIC_HOST if player_build() else "127.0.0.1"

## Exported builds (the downloads): the login screen shows only account and password, and the
## client always uses the public server. Running from the editor keeps the dev fields.
static func player_build() -> bool:
	return OS.has_feature("template")

## 4 straight directions + 4 diagonals (diagonal steps are slower, see CombatConfig).
enum Dir { NONE = 0, UP = 1, RIGHT = 2, DOWN = 3, LEFT = 4, UP_RIGHT = 5, DOWN_RIGHT = 6, DOWN_LEFT = 7, UP_LEFT = 8 }
const DIR_MAX := 8

const EQUIP_SLOTS: Array[String] = ["head", "neck", "body", "legs", "feet", "weapon", "shield", "ring", "ammo"]
const SKILL_IDS: Array[String] = ["sword", "axe", "club", "distance", "shielding", "magic"]

static func dir_vec(d: int) -> Vector2i:
	match d:
		Dir.UP: return Vector2i(0, -1)
		Dir.RIGHT: return Vector2i(1, 0)
		Dir.DOWN: return Vector2i(0, 1)
		Dir.LEFT: return Vector2i(-1, 0)
		Dir.UP_RIGHT: return Vector2i(1, -1)
		Dir.DOWN_RIGHT: return Vector2i(1, 1)
		Dir.DOWN_LEFT: return Vector2i(-1, 1)
		Dir.UP_LEFT: return Vector2i(-1, -1)
	return Vector2i.ZERO

static func is_diagonal(d: int) -> bool:
	return d >= Dir.UP_RIGHT and d <= Dir.UP_LEFT

static func vec_dir(v: Vector2i) -> int:
	if v == Vector2i(0, -1): return Dir.UP
	if v == Vector2i(1, 0): return Dir.RIGHT
	if v == Vector2i(0, 1): return Dir.DOWN
	if v == Vector2i(-1, 0): return Dir.LEFT
	if v == Vector2i(1, -1): return Dir.UP_RIGHT
	if v == Vector2i(1, 1): return Dir.DOWN_RIGHT
	if v == Vector2i(-1, 1): return Dir.DOWN_LEFT
	if v == Vector2i(-1, -1): return Dir.UP_LEFT
	return Dir.NONE
