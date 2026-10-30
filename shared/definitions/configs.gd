class_name Configs
extends RefCounted
## Balance configuration objects. Defaults below are only fallbacks: real values come
## from resources/data/config_*.json so they can be tuned without code changes.

class CombatConfig:
	var basic_attack_interval_ms := 2000
	var melee_attack_factor := 0.1        # max = skill * attack * factor + level * level_damage_factor
	var level_damage_factor := 0.5
	var min_damage_ratio := 0.3
	var distance_base_hit := 40
	var distance_hit_per_skill := 2.0
	var distance_max_hit := 95
	var shield_defense_factor := 1.5      # effective = shield_def * factor * s / (s + half_point)
	var shielding_half_point := 20.0       # diminishing returns for Shielding
	var block_roll_min := 0.5              # player shield block roll (fraction of effective defense)
	var monster_defense_roll_min := 0.0    # monster defense roll lower bound
	var armor_roll_min := 0.5
	var battle_lock_ms := 60000
	var max_target_distance := 12
	var pvp_enabled := false
	var potion_cooldown_ms := 1000
	var regen_interval_ms := 2000
	var respawn_block_radius_tiles := 5
	var corpse_lifetime_ms := 60000
	var loot_owner_window_ms := 10000
	var quick_loot_range := 1
	var loot_range := 1
	var chase_repath_ms := 600
	var death_xp_loss_ratio := 0.05
	## A death costs death_xp_loss_ratio of the total experience, but never more than this share
	## of the XP of the current level (D-075): on the cubic table 5% of the total grows into
	## several levels; this keeps a death under one level at any level.
	var death_xp_max_level_share := 0.5
	var shielding_tries_per_block := 1.0
	var weapon_tries_per_attack := 1.0
	var player_step_ms := 250
	var diagonal_step_multiplier := 1.4   # diagonal steps take longer (like classic tile MMOs)
	var monster_think_ms := 150
	var monster_return_regen := true
	var npc_interact_range := 3
	var object_interact_range := 1
	var logout_linger_ms := 60000
	var player_inventory_slots := 30
	var storage_slots := 60
	## "tibia": the classic table, (50/3)(L^3 - 6L^2 + 17L - 12) (D-073); "power": base * (L-1)^exponent.
	var xp_curve := "power"
	var xp_curve_base := 50.0
	var xp_curve_exponent := 2.0

class StaminaConfig:
	var max_stamina_minutes := 2520
	var rested_threshold_minutes := 2400     # the first 2 hours of a full stamina (D-104)
	var rested_premium_only := true           # the 50% bonus is a Premium benefit, as in Tibia (D-104)
	var low_threshold_minutes := 840
	var rested_xp_multiplier := 1.5
	var normal_xp_multiplier := 1.0
	var low_xp_multiplier := 0.5
	var zero_xp_multiplier := 0.0
	var regen_start_after_offline_minutes := 10
	var regen_offline_minutes_per_point_normal := 3.0
	var regen_offline_minutes_per_point_rested := 6.0
	var drain_per_minute_hunting := 1.0

class PartyConfig:
	var max_members := 8
	var invite_timeout_ms := 60000
	var shared_max_distance_tiles := 30
	var shared_max_floor_diff := 1
	var shared_level_ratio_num := 2
	var shared_level_ratio_den := 3
	var shared_contribution_window_ms := 120000
	var shared_xp_min_monster_xp := 5      # D-076: was 20; the early creatures (wolf 14, thornling 16) now qualify
	var shared_bonus_1_vocation := 1.2
	var shared_bonus_2_vocations := 1.3
	var shared_bonus_3_vocations := 1.6
	var shared_bonus_4_plus_vocations := 2.0
	var shared_requires_leader_not_battle_locked := true
	var evaluate_interval_ms := 1000
	var offline_member_timeout_ms := 300000
	var follow_max_distance := 30
	var follow_path_fail_ms := 4000
	var follow_keep_distance := 1

	func vocation_bonus(distinct: int) -> float:
		if distinct >= 4: return shared_bonus_4_plus_vocations
		match distinct:
			3: return shared_bonus_3_vocations
			2: return shared_bonus_2_vocations
			1: return shared_bonus_1_vocation
		return 1.0

class TrainingConfig:
	var dummy_tries_per_tick := 1.0
	var dummy_magic_mana_per_tick := 12.0
	var offline_min_minutes := 10
	var offline_max_minutes := 720
	var offline_ticks_per_minute := 30.0
	var offline_counter_regen_per_minute := 1.0
	var offline_premium_only := true          # training at the statue is a Premium benefit (D-104)
	var offline_premium_bonus := 0.05         # +5% offline progress for Premium (D-104)
	var offline_allowed_skills := ["sword", "axe", "club", "distance", "magic", "shielding"]

## Server runtime settings (not balance). Loaded from resources/data/server_config.json,
## overridable from the command line.
class ServerConfig:
	var server_name := "Strings Dev Server"
	var port := 7878
	var max_clients := 64
	var tick_ms := 50
	var data_dir := "user://server_data"
	var dev_mode := true
	## GM accounts live in <data_dir>/security/gm.json (owner tab of the GM panel), never here.
	## admin_accounts only counts on throw-away test servers started with --gm-insecure-test.
	var admin_accounts := []
	var gm_insecure_test := false
	var password_iterations := 200000      # PBKDF2 rounds; hashed off the game loop above HashJobs.ASYNC_MIN
	var autosave_interval_ms := 60000
	var max_msgs_per_second := 40
	var kick_msgs_per_second := 150
	var max_login_failures := 5
	var backup_on_start := true
	var backups_to_keep := 14            # start-up backups (one a day with the daily server save)
	## Backups while running (docs/BACKUPS.md): every N minutes everyone is saved and the data
	## copied to <data dir>_backups/hourly/ (0 = off; --no-backup turns it off too).
	var hourly_backup_minutes := 60
	var hourly_backups_to_keep := 48
	## Daily server save (docs/RESTART.md): "HH:MM" in UTC ("09:00" = 6:00 in Brasília) or "" for
	## none. The announced restart starts daily_save_warning_s before it. Public server only
	## (--daily-save=HH:MM in deploy/strings-server.service).
	var daily_save_utc := ""
	var daily_save_warning_s := 300
	var motd := "Welcome to Strings."
	## Oldest client release (Fe4rConst.CLIENT_BUILD) allowed to log in. Raise it when a release
	## changes the client in a way older ones cannot follow; they are told to download the new one.
	var min_client_build := 1
	## Public server: only the newest client release (Fe4rConst.CLIENT_BUILD, shared with this
	## server) may log in; older ones are told to download it. --require-latest-client.
	var require_latest_client := false
	## Encrypted login (D-096, NetSecurity): the game also listens over DTLS on this UDP port.
	## -1 = the game port + 1 (what clients expect), 0 = off. --secure-port=N.
	var secure_port := -1
	## Where the DTLS key and certificate live ("" = <data_dir>/security). Made on first start.
	var dtls_dir := ""
	## Sign-up and login only over DTLS: the plain port then only tells older clients to download
	## the new version. Turn on once the client that speaks DTLS is published.
	## --require-secure-login.
	var require_secure_login := false
	## Discord announcements (AnnounceService, docs/DISCORD.md): levels worth a post.
	var announce_levels := [25, 50, 75, 100]
	var log_file := "user://logs/server.log"
	## Area of interest (docs/PERFORMANCE.md): a client only hears about creatures, corpses
	## and fields inside this box around its character. The default covers the screen and the
	## largest minimap view, so nothing visible changes. Entities leave the box only past the
	## margin, so one step back and forth at the edge does not spam enter/leave.
	var aoi_half_w := 37
	var aoi_half_h := 28
	var aoi_margin := 3
	## Reconnect: a character that dropped its connection keeps its runtime state (Hunt
	## Analyzer, cooldowns, buffs, target) for this long, so logging back in resumes it.
	var resume_window_ms := 120000
	## Website API (WebApi, docs/WEBSITE.md): HTTP on TCP for account sign-up and server
	## status. 0 = off. Bind to 127.0.0.1 and put a reverse proxy (Caddy) with HTTPS in front.
	var http_port := 0
	var http_bind := "127.0.0.1"
	## Origin allowed to call the API from a browser (CORS), e.g. "https://strings.example.com".
	## Empty when the site and the API share a domain (the proxy serves both).
	var http_cors_origin := ""
	## Accounts one network address may create through the website per hour.
	var web_signups_per_hour := 3
	## New accounts from all addresses together in 10 minutes (D-082): a flood from many
	## addresses (each under its own limit) cannot fill the disk, burn CPU on password hashing
	## or spend the e-mail quota. Game and website count together.
	var signups_per_10min := 20
	## One in-game sign-up attempt per connection in this time (D-082).
	var register_interval_ms := 2000
	## Public servers: accounts are made on the website and play only after confirming their
	## e-mail. In-game sign-up is closed (it has no e-mail). Off for local and test servers.
	var require_email_confirmation := false
	## Public address of the website, used in links sent by e-mail ("https://jogue.exemplo.com").
	var site_url := ""
	## E-mail (Mailer, docs/WEBSITE.md): "log" only writes messages to the server log (tests,
	## local servers); "brevo" or "resend" send them through that service's HTTP API. The API key
	## comes from the STRINGS_MAIL_API_KEY environment variable, never from this file.
	var mail_provider := "log"
	var mail_from := ""
	var mail_from_name := "Strings"
	## Buying Spools on the website (SpoolPayments, D-106): "off", "mercadopago" (the access token
	## comes from the STRINGS_MP_ACCESS_TOKEN environment variable, never from this file) or
	## "fake" (dev servers only: an approve button for tests).
	var payments_provider := "off"

static func make(cls, d) -> Object:
	var o: Object = cls.new()
	if d is Dictionary:
		DefUtil.fill(o, d)
	return o
