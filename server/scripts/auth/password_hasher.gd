class_name PasswordHasher
extends RefCounted
## PBKDF2-HMAC-SHA256 with random per-account salt. Passwords are never stored in plaintext.

static func hash_password(password: String, iterations: int) -> Dictionary:
	var salt := Crypto.new().generate_random_bytes(16)
	var dk := pbkdf2_sha256(password.to_utf8_buffer(), salt, iterations)
	return {"algo": "pbkdf2_sha256", "iterations": iterations, "salt": Marshalls.raw_to_base64(salt), "hash": Marshalls.raw_to_base64(dk)}

static func verify(password: String, stored: Dictionary) -> bool:
	if password == "":
		return false                # an empty HMAC key errors out; no account has an empty password
	if str(stored.get("algo", "")) != "pbkdf2_sha256":
		return false
	var salt := Marshalls.base64_to_raw(str(stored.get("salt", "")))
	var expected := Marshalls.base64_to_raw(str(stored.get("hash", "")))
	var dk := pbkdf2_sha256(password.to_utf8_buffer(), salt, int(stored.get("iterations", 1)))
	return constant_time_eq(dk, expected)

static func pbkdf2_sha256(password: PackedByteArray, salt: PackedByteArray, iterations: int) -> PackedByteArray:
	var crypto := Crypto.new()
	var block := salt.duplicate()
	block.append_array(PackedByteArray([0, 0, 0, 1]))
	var u := crypto.hmac_digest(HashingContext.HASH_SHA256, password, block)
	var t := u.duplicate()
	for _i in range(1, maxi(1, iterations)):
		u = crypto.hmac_digest(HashingContext.HASH_SHA256, password, u)
		for j in 32:
			t[j] = t[j] ^ u[j]
	return t

static func constant_time_eq(a: PackedByteArray, b: PackedByteArray) -> bool:
	if a.size() != b.size():
		return false
	var diff := 0
	for i in a.size():
		diff |= a[i] ^ b[i]
	return diff == 0
