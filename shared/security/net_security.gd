class_name NetSecurity
extends RefCounted
## Encrypted login (D-096): the game connection runs over DTLS on a second UDP port.
##
## - The server keeps a private key and a self-signed certificate in <data dir>/security/
##   (dtls.key, dtls.crt), made on its first start. The key never leaves that machine.
## - The client trusts exactly one certificate per server (pinning): the public server's is
##   shipped in the client (resources/security/public_server.crt, public by nature); a server
##   on this computer (local play, test servers) leaves its certificate in
##   user://dtls_trust/<secure port>.crt, where the clients started from this project find it.
## - The plain port (Fe4rConst.DEFAULT_PORT) stays open for older clients: with
##   require_secure_login it only tells them to download the new version.

const COMMON_NAME := "strings-server"
const PUBLIC_CERT := "res://resources/security/public_server.crt"
const TRUST_DIR := "user://dtls_trust"
const KEY_FILE := "dtls.key"
const CERT_FILE := "dtls.crt"

## The DTLS port that goes with a game port: the next one (7878 -> 7879).
static func secure_port(port: int) -> int:
	return port + 1

static func local_trust_path(p_secure_port: int) -> String:
	return "%s/%d.crt" % [TRUST_DIR, p_secure_port]

## The certificate a client pins for this server, or null when it has none (an unknown server:
## the client falls back to the plain port, as before D-096).
static func pinned_cert(host: String, port: int) -> X509Certificate:
	var path := PUBLIC_CERT if host == Fe4rConst.PUBLIC_HOST else local_trust_path(secure_port(port))
	if not FileAccess.file_exists(path):
		return null
	var cert := X509Certificate.new()
	if cert.load(path) != OK:
		return null
	return cert

## Client side: TLS options for this server, or null to use the plain port.
static func client_options(host: String, port: int) -> TLSOptions:
	var cert := pinned_cert(host, port)
	if cert == null:
		return null
	return TLSOptions.client(cert, COMMON_NAME)

## Server side: loads the key and certificate from `dir`, making them on the first start.
## Writes the certificate (public) where local clients look for it. Returns null on failure
## (`why` gets the reason).
static func server_options(dir: String, p_secure_port: int, why: Array = []) -> TLSOptions:
	DirAccess.make_dir_recursive_absolute(dir)
	var key_path := dir.path_join(KEY_FILE)
	var cert_path := dir.path_join(CERT_FILE)
	var key := CryptoKey.new()
	var cert := X509Certificate.new()
	if FileAccess.file_exists(key_path) and FileAccess.file_exists(cert_path):
		if key.load(key_path) != OK or cert.load(cert_path) != OK:
			why.append("cannot read %s or %s" % [key_path, cert_path])
			return null
	else:
		var c := Crypto.new()
		key = c.generate_rsa(2048)
		var now := Time.get_datetime_dict_from_system(true)
		var from := "%04d%02d%02d000000" % [now.year, now.month, now.day]
		var to := "%04d%02d%02d000000" % [now.year + 20, now.month, mini(now.day, 28)]
		cert = c.generate_self_signed_certificate(key, "CN=%s,O=Strings,C=BR" % COMMON_NAME, from, to)
		if key.save(key_path) != OK or cert.save(cert_path) != OK:
			why.append("cannot write %s" % dir)
			return null
		# owner-only on Linux (the VM); a no-op on Windows
		FileAccess.set_unix_permissions(key_path, FileAccess.UNIX_READ_OWNER | FileAccess.UNIX_WRITE_OWNER)
	DirAccess.make_dir_recursive_absolute(TRUST_DIR)
	cert.save(local_trust_path(p_secure_port))
	return TLSOptions.server(key, cert)
