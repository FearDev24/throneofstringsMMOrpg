# Real-client end-to-end runs (tests/e2e) on a scratch server. Nothing real is touched:
# - the server runs on its own port with a COPY of the test data;
# - the clients use a scratch GM key file (never the owner's gm_device.json);
# - the user's ui_prefs / spellbar / minimap .cfg are backed up and restored around the run.
#
#   .\tools\e2e_run.ps1 -Data e2e_audit -Fresh -Runs "windows=dev:pw123456:Bram" -Script "res://tests/e2e/ui_audit_e2e.gd"
#   .\tools\e2e_run.ps1 -Data e2e_party -Fresh -Runs "party_lead=promo3:pw123456:Ilsa+party_member=promo4:pw123456:Oren"
# Runs separated by ";" go one after the other (a new client process each); "+" runs together.
#
# Test data lives OUTSIDE the repo in $Work (default %LOCALAPPDATA%\StringsE2E): `promodata_base`
# is the template server data folder (test accounts only: dev and admin are the test GMs). Each
# -Data name is a copy of it; screenshots and logs go to $Work\out\<Data>\<phase>\.
param([string]$Data, [switch]$Fresh, [string]$Runs, [int]$Port = 7941, [string]$Out = "", [string]$Script = "",
      [switch]$Lab, [string]$Proto = "", [string]$Extra = "", [string]$WinSize = "1366x768",
      [string]$Work = "$env:LOCALAPPDATA\StringsE2E", [ValidateSet("pc", "mobile")][string]$Hud = "pc",
      [switch]$EmailConfirm, [string]$ServerExtra = "")
# -EmailConfirm: accounts need a confirmed e-mail (sign-up in the game sends the link; with no
#   mail key it goes to server.log) and the website API runs on 127.0.0.1:<Port+60>.
# -ServerExtra: more server options, e.g. "--require-secure-login" (D-096).
. "$PSScriptRoot\_godot.ps1"
$root = $Fe4rRoot
$con = $Godot
$ud = "$env:APPDATA\Godot\app_userdata\Strings"
$bk = "$Work\prefs_backup"
if (-not (Test-Path "$Work\promodata_base")) { throw "No test data template at $Work\promodata_base (a server data folder with test accounts)." }
if (-not $Out) { $Out = "$Work\out\$Data" }
New-Item -ItemType Directory -Force $bk, $Out | Out-Null
Get-ChildItem $ud -Filter *.cfg | Copy-Item -Destination $bk -Force
if ($Fresh -or -not (Test-Path "$Work\$Data")) {
  Remove-Item -Recurse -Force "$Work\$Data" -ErrorAction SilentlyContinue
  Copy-Item -Recurse "$Work\promodata_base" "$Work\$Data"
}
$srv = Start-Process -PassThru -FilePath $con -WindowStyle Hidden -RedirectStandardOutput "$Out\server.log" -RedirectStandardError "$Out\server.err.log" -ArgumentList (@('--headless','--path',"`"$root`"",'--','--server',"--port=$Port","--data-dir=$Work\$Data",'--no-backup','--gm-insecure-test') + $(if ($EmailConfirm) { @("--http-port=$($Port + 60)") } else { @('--no-email-confirmation') }) + $(if ($ServerExtra) { $ServerExtra -split ' ' } else { @() }) + $(if ($Lab) { @('--cosmetics-lab') } else { @() }) + $(if ($Proto) { @("--proto=$Proto") } else { @() }))
Start-Sleep 6
$codes = @()
try {
  $cfg = Get-Content "$bk\ui_prefs.cfg" -Raw
  # the HUD under test, and no "switch HUD?" question (a phone never sees it; prefs restored after)
  $cfg = $cfg -replace '(?m)^hud=.*$', "hud=`"$Hud`""
  if ($cfg -match '(?m)^never_ask=') { $cfg = $cfg -replace '(?m)^never_ask=.*$', 'never_ask=true' } else { $cfg = $cfg -replace '(?m)^(hud=.*)$', "`$1`r`nnever_ask=true" }
  [IO.File]::WriteAllText("$ud\ui_prefs.cfg", $cfg)
  $x = 0
  foreach ($seq in $Runs.Split(";")) {
    $procs = @()
    foreach ($r in $seq.Split("+")) {
      $phase, $acct = $r.Split("=")
      $o = "$Out\$phase"
      New-Item -ItemType Directory -Force $o | Out-Null
      # windows always on screen (never a negative --window=: it caused GPU driver resets)
      $a = @('--path',"`"$root`"",'--','--client','--windowed','--pc',"--window-size=$WinSize","--window=$x,0",'--host=127.0.0.1',"--port=$Port",'--lang=pt_BR',"--auto=$acct","--gm-keyfile=$Work\scratch_gmkey.json","--e2e=$(if ($Script) { $Script } else { "res://tests/e2e/sanctum_e2e.gd" })","--e2e-out=$o","--e2e-phase=$phase") + $(if ($Proto) { @("--proto=$Proto") } else { @() }) + $(if ($Extra) { $Extra -split ' ' } else { @() })
      $pr = Start-Process -PassThru -RedirectStandardOutput "$o\client.log" -RedirectStandardError "$o\client.err.log" -FilePath $con -ArgumentList $a
      $null = $pr.Handle
      $procs += $pr
      $x += 400
      Start-Sleep 3
    }
    foreach ($p in $procs) { $p.WaitForExit(); $codes += $p.ExitCode }
  }
} finally {
  Stop-Process -Id $srv.Id -Force -ErrorAction SilentlyContinue
  Get-ChildItem $bk -Filter *.cfg | Copy-Item -Destination $ud -Force
  foreach ($f in Get-ChildItem $bk -Filter *.cfg) { if ((Get-FileHash $f.FullName).Hash -ne (Get-FileHash "$ud\$($f.Name)").Hash) { "PREF MISMATCH $($f.Name)" } }
}
"exit codes: $codes"
"output: $Out"
Get-ChildItem $Out -Recurse -Filter client.err.log | ForEach-Object { Get-Content $_.FullName | Select-String "SCRIPT ERROR|Parse Error" -Context 0,2 | Select-Object -First 6 }
