extends E2EDriver
## Client error reports (launch review suggestion 10) through the real client and server: an
## error on this client reaches the server, and the GM command /errors lists it.
##   .\tools\e2e_run.ps1 -Data e2e_errors -Fresh -Runs "erros=dev:pw123456:Bram" -Script "res://tests/e2e/client_errors_e2e.gd"

func run() -> void:
	push_error("e2e probe: a client error to report")
	await sleep(2.0)
	await gm("/errors")
	var ok := await wait(func():
		for l in log_lines:
			if l.contains("SYS") and l.contains("e2e probe: a client error to report"):
				return true
		return false, 8, "/errors lists the probe")
	check("the client's error reached the server and /errors lists it", ok)
