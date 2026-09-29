class_name RecoveryWords
extends RefCounted
## The GM recovery phrase: 12 words picked at random from a list of 2048 (132 bits, the same
## strength as a crypto wallet's 12-word seed). The list is our own: short, pronounceable
## two-syllable words (consonant-vowel pairs), easy to write on paper and read back.
## The server keeps only a slow hash of the phrase, never the words.

const COUNT := 12
const CONS := "bdfghjklmnprstvz"     # 16 consonants
const VOWELS := "aeiou"

static var _list: PackedStringArray = []

## 2048 distinct words: syllable a = n % 80, syllable b = (3 * (n / 80) + a) % 80.
## (3 is coprime with 80, so every n in 0..2047 gives a different pair.)
static func words() -> PackedStringArray:
	if _list.is_empty():
		var syl: PackedStringArray = []
		for c in CONS:
			for v in VOWELS:
				syl.append(c + v)
		for n in 2048:
			var a := n % 80
			var b := (3 * (n / 80) + a) % 80
			_list.append(syl[a] + syl[b])
	return _list

static func generate() -> String:
	var w := words()
	var out: PackedStringArray = []
	var bytes := Crypto.new().generate_random_bytes(COUNT * 2)
	for i in COUNT:
		out.append(w[((bytes[2 * i] << 8) | bytes[2 * i + 1]) % 2048])
	return " ".join(out)

## Lower case, single spaces; "" when it is not 12 words from the list.
static func normalize(phrase: String) -> String:
	var parts := phrase.to_lower().strip_edges().split(" ", false)
	if parts.size() != COUNT:
		return ""
	var w := words()
	for p in parts:
		if not w.has(p):
			return ""
	return " ".join(parts)
