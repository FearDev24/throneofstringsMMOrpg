class_name TestCase
extends RefCounted
## Minimal test base (no external dependency). Methods named test_* are run by
## tests/run_tests.gd; before_each() runs before every test.

var failures: Array[String] = []
var current := ""
var checks := 0

func before_each() -> void:
	pass

## Called after each test by tests/run_tests.gd (cleanup: temp folders, the language).
func after_each() -> void:
	pass

func fail(msg: String) -> void:
	failures.append("%s: %s" % [current, msg])

func assert_true(v: bool, msg := "expected true") -> void:
	checks += 1
	if not v: fail(msg)

func assert_false(v: bool, msg := "expected false") -> void:
	checks += 1
	if v: fail(msg)

func assert_eq(a, b, msg := "") -> void:
	checks += 1
	if typeof(a) != typeof(b) and not ((a is int or a is float) and (b is int or b is float)):
		fail("%s expected %s (%s) got %s (%s)" % [msg, str(b), type_string(typeof(b)), str(a), type_string(typeof(a))])
	elif a != b:
		fail("%s expected %s got %s" % [msg, str(b), str(a)])

func assert_ne(a, b, msg := "") -> void:
	checks += 1
	if a == b: fail("%s expected != %s" % [msg, str(b)])

func assert_near(a: float, b: float, eps := 0.001, msg := "") -> void:
	checks += 1
	if absf(a - b) > eps: fail("%s expected ~%f got %f" % [msg, b, a])

func assert_gt(a, b, msg := "") -> void:
	checks += 1
	if not (a > b): fail("%s expected %s > %s" % [msg, str(a), str(b)])

func assert_ge(a, b, msg := "") -> void:
	checks += 1
	if not (a >= b): fail("%s expected %s >= %s" % [msg, str(a), str(b)])

func assert_lt(a, b, msg := "") -> void:
	checks += 1
	if not (a < b): fail("%s expected %s < %s" % [msg, str(a), str(b)])
