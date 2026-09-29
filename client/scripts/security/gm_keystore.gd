class_name GmKeyStore
extends RefCounted
## This computer's GM key (docs/SECURITY.md). An RSA key pair is made here. The server gets
## only the PUBLIC key. The private key never leaves this computer: it is stored in user://,
## encrypted with AES-256 under a key derived from the owner's passphrase (PBKDF2-SHA256).
## Without the passphrase the file is useless, and without the file the passphrase is.

static var path := "user://gm_device.json"   # tests point it elsewhere
const ITERATIONS := 60000

static func exists() -> bool:
	return FileAccess.file_exists(path)

static func info() -> Dictionary:
	if not exists():
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	return d if d is Dictionary else {}

## A new key pair waits here until the server accepts it, so a failed authorization never
## touches the key that already works.
static func pending_path() -> String:
	return path + ".pending"

static func discard_pending() -> void:
	if FileAccess.file_exists(pending_path()):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(pending_path()))

## Makes a new key pair and saves the private half encrypted (as pending until the server
## accepts it: set_device_id). Returns the public PEM.
static func create(passphrase: String) -> String:
	var crypto := Crypto.new()
	var key := crypto.generate_rsa(2048)
	var salt := crypto.generate_random_bytes(16)
	var iv := crypto.generate_random_bytes(16)
	var pem := key.save_to_string(false)
	var ct := _aes(true, _derive(passphrase, salt), iv, _pad(pem.to_utf8_buffer()))
	var d := {"v": 1, "device": "", "pub": key.save_to_string(true), "salt": Marshalls.raw_to_base64(salt),
		"iv": Marshalls.raw_to_base64(iv), "key": Marshalls.raw_to_base64(ct), "iter": ITERATIONS}
	_write(d, pending_path())
	return str(d["pub"])

## The server accepted the pending key: it becomes this computer's key.
static func set_device_id(id: String) -> void:
	var d = JSON.parse_string(FileAccess.get_file_as_string(pending_path())) if FileAccess.file_exists(pending_path()) else info()
	if not d is Dictionary:
		return
	d["device"] = id
	_write(d)
	discard_pending()

static func forget() -> void:
	if exists():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

## Signs `payload` with the stored key. Returns base64, or "" when the passphrase is wrong.
static func sign(passphrase: String, payload: String) -> String:
	var d := info()
	if d.is_empty():
		return ""
	var salt := Marshalls.base64_to_raw(str(d.get("salt", "")))
	var iv := Marshalls.base64_to_raw(str(d.get("iv", "")))
	var raw := _aes(false, _derive(passphrase, salt, int(d.get("iter", ITERATIONS))), iv, Marshalls.base64_to_raw(str(d.get("key", ""))))
	var pem := _unpad(raw).get_string_from_utf8()
	var key := CryptoKey.new()
	if not pem.begins_with("-----BEGIN") or key.load_from_string(pem, false) != OK:
		return ""
	var sig := Crypto.new().sign(HashingContext.HASH_SHA256, payload.sha256_buffer(), key)
	return Marshalls.raw_to_base64(sig)

static func _derive(passphrase: String, salt: PackedByteArray, iterations := ITERATIONS) -> PackedByteArray:
	return PasswordHasher.pbkdf2_sha256(passphrase.to_utf8_buffer(), salt, iterations)

static func _aes(enc: bool, key: PackedByteArray, iv: PackedByteArray, data: PackedByteArray) -> PackedByteArray:
	var aes := AESContext.new()
	aes.start(AESContext.MODE_CBC_ENCRYPT if enc else AESContext.MODE_CBC_DECRYPT, key, iv)
	var out := aes.update(data)
	aes.finish()
	return out

static func _pad(b: PackedByteArray) -> PackedByteArray:
	var n := 16 - b.size() % 16
	var out := b.duplicate()
	for i in n:
		out.append(n)
	return out

static func _unpad(b: PackedByteArray) -> PackedByteArray:
	if b.is_empty():
		return b
	var n := b[b.size() - 1]
	if n < 1 or n > 16 or n > b.size():
		return PackedByteArray()
	return b.slice(0, b.size() - n)

static func _write(d: Dictionary, to := "") -> void:
	var f := FileAccess.open(to if to != "" else path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d))
		f.close()
