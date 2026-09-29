class_name Totp
extends RefCounted
## Time-based one-time codes (RFC 6238, HMAC-SHA1, 30 s, 6 digits): the same codes phone
## authenticator apps (Google Authenticator, Authy, Microsoft Authenticator...) show.
## Secrets travel as base32 (RFC 4648, no padding), the "setup key" those apps accept.

const PERIOD := 30
const DIGITS := 6
const B32 := "ABCDEFGHIJKLMNOPQRSTUVWXYZ234567"

static func new_secret() -> String:
	return base32_encode(Crypto.new().generate_random_bytes(20))

static func base32_encode(b: PackedByteArray) -> String:
	var out := ""
	var buf := 0
	var bits := 0
	for byte in b:
		buf = (buf << 8) | byte
		bits += 8
		while bits >= 5:
			bits -= 5
			out += B32[(buf >> bits) & 31]
	if bits > 0:
		out += B32[(buf << (5 - bits)) & 31]
	return out

static func base32_decode(s: String) -> PackedByteArray:
	var out := PackedByteArray()
	var buf := 0
	var bits := 0
	for ch in s.to_upper().replace(" ", "").replace("=", ""):
		var v := B32.find(ch)
		if v < 0:
			return PackedByteArray()
		buf = ((buf << 5) | v) & 0xFFFF
		bits += 5
		if bits >= 8:
			bits -= 8
			out.append((buf >> bits) & 0xFF)
	return out

## The code for a time step (step = unix seconds / 30).
static func code_at(secret_b32: String, step: int) -> String:
	var key := base32_decode(secret_b32)
	var msg := PackedByteArray()
	msg.resize(8)
	for i in 8:
		msg[7 - i] = (step >> (8 * i)) & 0xFF
	var h := HMACContext.new()
	h.start(HashingContext.HASH_SHA1, key)
	h.update(msg)
	var mac := h.finish()
	var off := mac[19] & 0x0F
	var bin := ((mac[off] & 0x7F) << 24) | (mac[off + 1] << 16) | (mac[off + 2] << 8) | mac[off + 3]
	return str(bin % 1000000).pad_zeros(DIGITS)

## Returns the matching time step (current, one before or one after, for clock drift), or -1.
static func match_step(secret_b32: String, code: String, unix_now: int) -> int:
	var c := code.strip_edges().replace(" ", "")
	if c.length() != DIGITS or not c.is_valid_int():
		return -1
	var now_step := unix_now / PERIOD
	for d in [0, -1, 1]:
		if code_at(secret_b32, now_step + d) == c:
			return now_step + d
	return -1

## The link phone apps turn into an entry (also what a QR code would hold).
static func otpauth_uri(secret_b32: String, account: String, issuer := "Throne of Strings") -> String:
	return "otpauth://totp/%s:%s?secret=%s&issuer=%s&digits=6&period=30" % [issuer.uri_encode(), account.uri_encode(), secret_b32, issuer.uri_encode()]
