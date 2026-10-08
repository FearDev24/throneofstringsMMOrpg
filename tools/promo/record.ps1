# Promo videos (docs/PROMO.md), step 1: records one scene. A scratch server runs on
# <Work>\promodata (restored from <Work>\promodata_base before each scene; test copies, never the
# real save), the companions are headless bot clients, and the camera client (Bram, GM) is
# written to <Work>\clips\<scene>.avi at 1920x1080 by Godot's movie writer. A temporary
# override.cfg sets the window size and is always removed. The client prefs are backed up and
# restored byte for byte.
#   .\tools\promo\record.ps1 -Scene town|hunt|frost|boss|pc
param([Parameter(Mandatory)][string]$Scene, [string]$Work = "")
$ErrorActionPreference = "Stop"
. "$PSScriptRoot\..\_godot.ps1"
$root = $Fe4rRoot
$sp = if ($Work) { $Work } else { "$root\build\promo" }
$con = $Godot
$gui = $Godot -replace "_console\.exe$", ".exe"
$port = 7920
$out = "$sp\clips"
New-Item -ItemType Directory -Force $out | Out-Null
$key = "$sp\gm_test_key.json"
if (-not (Test-Path "$sp\promodata_base")) { throw "missing $sp\promodata_base (docs/PROMO.md)" }

# ---- scenes: camera say-script, bots (account:password:Character -> say-script), length ----
$S = @{}
$S["town"] = @{ len = 26; cine = $true; cam = "!tile 17,18@9.2|!tile 25,20@13.5"; bots = @{
    "admin:pw123456:Lyra"  = "!tile 15,18@9.8|!tile 22,20@14.2"
    "promo3:pw123456:Ilsa" = "!tile 19,18@10.1|!tile 27,20@14.5"
    "promo4:pw123456:Oren" = "!tile 17,20@10.4|!tile 25,22@14.8" } }
$S["hunt"] = @{ len = 30; cine = $true; cam = "/god on@7.4|/nocd on@8.4|/goto 44 38 greenwood@9.4|/c Lyra@10.4|/c Ilsa@11.4|/c Oren@12.4|/spawn orc 5@14.4|/spawn orc_chief 1@15.4|!target@16.4|kor vas@17|kor terr vas@19.5|kor vas@22.5|kor lata@25.5"; bots = @{
    "admin:pw123456:Lyra"  = "/god on@7.5|/nocd on@8.5|!tile 41,36@13|!target@16.4|ist sag@17.2|ist sanc@19|tempes sanc min@21.5|ist sag@24.5"
    "promo3:pw123456:Ilsa" = "!tile 40,39@13.3|!target@16.5|ist pyra@17.4|tempes pyra@20|ist pyra@23|ist vol@25.5"
    "promo4:pw123456:Oren" = "!tile 39,37@13.6|!target@16.6|ist gel@17.8|unda gel@20.5|vaen mor@22.8|ist terr@25" } }
$S["boss"] = @{ len = 32; cine = $true; cam = "/god on@7.4|/nocd on@8.4|/goto 14 21 frayed_ruins@9.4|/c Lyra@10.4|/c Ilsa@11.4|/c Oren@12.4|/spawn unspooler 1@14|!tile 13,21@14.6|!target@16.5|kor vas@17.2|kor terr vas@19.8|kor vas dur@22.8|kor lata@26|kor vas@28.5"; bots = @{
    "admin:pw123456:Lyra"  = "/god on@7.5|/nocd on@8.5|!tile 12,19@13|!target@16.5|ist sag@17.5|tempes sanc min@20|ist sag dur@23|ist sanc@26|ist sag@28.5"
    "promo3:pw123456:Ilsa" = "!tile 12,23@13.3|!target@16.6|ist pyra@18|tempes pyra@21|ist pyra dur@24|tempes vol@27"
    "promo4:pw123456:Oren" = "!tile 10,21@13.6|!target@16.7|ist gel@18.5|vaen mor@21.5|unda gel@24.5|tempes gel@27.5" } }
$S["frost"] = @{ len = 26; cine = $true; cam = "/god on@7.4|/nocd on@8.4|/goto 36 16 frostfen_reach@9.4|/c Ilsa@10.4|/spawn hoarfrost_wyrm 1@12|!target@13.2|kor vas@14|kor terr vas@16.6|kor vas dur@19.6|kor lata@22.5"; bots = @{
    "promo3:pw123456:Ilsa" = "!tile 33,17@11.2|!target@13.4|tempes pyra@14.5|ist pyra@17.5|ist pyra dur@20.5|ist vol@23" } }
$S["pc"] = @{ len = 24; cine = $false; cam = "!daily@7.2|/god on@7.4|/nocd on@8.4|/goto 44 38 greenwood@9.4|/spawn orc 4@10.4|!target@11.5|kor vas@12.2|kor terr vas@14.8|kor vas@17.8|kor lata@20.5"; bots = @{} }
if (-not $S.ContainsKey($Scene)) { throw "unknown scene $Scene" }
$sc = $S[$Scene]

$ud = "$env:APPDATA\Godot\app_userdata\Strings"
$bk = "$sp\prefs_bak"
New-Item -ItemType Directory -Force $bk | Out-Null
Get-ChildItem $ud -Filter *.cfg | Copy-Item -Destination $bk -Force
$ov = "$root\override.cfg"
if (Test-Path $ov) { throw "override.cfg already exists" }
$procs = @()
# every scene starts from the same clean data (characters at the temple, full health)
Remove-Item -Recurse -Force "$sp\promodata" -ErrorAction SilentlyContinue
Copy-Item -Recurse "$sp\promodata_base" "$sp\promodata"
try {
    $procs += Start-Process -PassThru -FilePath $con -WindowStyle Hidden -RedirectStandardOutput "$sp\srv_$Scene.log" -ArgumentList @('--headless','--path',"`"$root`"",'--','--server',"--port=$port","--data-dir=$sp\promodata",'--no-backup','--gm-insecure-test','--no-email-confirmation')
    Start-Sleep 6
    foreach ($b in $sc.bots.Keys) {
        $say = '"--say=' + $sc.bots[$b] + '"'
        $procs += Start-Process -PassThru -FilePath $con -WindowStyle Hidden -ArgumentList @('--headless','--path',"`"$root`"",'--','--client','--windowed','--host=127.0.0.1',"--port=$port","--auto=$b","--gm-keyfile=$key",$say,"--shot=quit@$($sc.len + 1)")
    }
    Set-Content -Path $ov -Value "[display]`n`nwindow/size/window_width_override=1920`nwindow/size/window_height_override=1080" -Encoding ascii
    $cargs = @('--path',"`"$root`"",'--write-movie',"$out\$Scene.avi",'--fixed-fps','30','--max-fps','30','--','--client','--windowed','--host=127.0.0.1',"--port=$port",'--lang=pt_BR','--auto=dev:pw123456:Bram',"--gm-keyfile=$key",('"--say=' + $sc.cam + '"'),"--shot=quit@$($sc.len)")
    if ($sc.cine) { $cargs += '--cinematic' }
    $cam = Start-Process -PassThru -FilePath $gui -ArgumentList $cargs
    Start-Sleep 3
    Remove-Item $ov -Force            # read at start-up only
    $cam.WaitForExit()
    Start-Sleep 2
} finally {
    if (Test-Path $ov) { Remove-Item $ov -Force }
    foreach ($p in $procs) { if (-not $p.HasExited) { Stop-Process -Id $p.Id -Force } }
    Get-ChildItem $bk -Filter *.cfg | Copy-Item -Destination $ud -Force
    foreach ($f in Get-ChildItem $bk -Filter *.cfg) { if ((Get-FileHash $f.FullName).Hash -ne (Get-FileHash "$ud\$($f.Name)").Hash) { "PREF MISMATCH $($f.Name)" } }
}
"recorded $out\$Scene.avi"
