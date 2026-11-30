# Releases one WA app to every clinic PC (run on LEE-PC only - the signing key lives here).
#   powershell -File C:\Projects\wa-releases\tools\release.ps1 -App wa-tools
# Steps (stops at the first problem, nothing half-published):
#   1. the app's repo must be clean and pushed; its version must be newer than the one already released
#   2. tag vX.Y.Z on that commit (or use the existing tag if it is the same commit) and push it
#   3. build with the app's own build.ps1 (which checks the version is the same in every file)
#   4. upload the installer as a GitHub release in Bennel01/wa-releases (public: installers only, no source, no keys)
#   5. update latest.json, sign it with the release key, commit and push - clinic PCs pick it up on their next check
#   6. put the installer(s) on the WA Control Centre Clinic Software page (publish-catalogue.js)
param([Parameter(Mandatory = $true)][string]$App, [switch]$SkipBuild)
$ErrorActionPreference = 'Stop'
$rel = Split-Path $PSScriptRoot -Parent
$cfgAll = Get-Content "$rel\apps.json" -Raw | ConvertFrom-Json
$cfg = $cfgAll.$App
if (-not $cfg) { throw "unknown app '$App' - known: $(($cfgAll.PSObject.Properties.Name) -join ', ')" }
function Quiet { param([scriptblock]$B) $old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'; try { $o = & $B 2>$null; @{ ok = ($LASTEXITCODE -eq 0); out = $o } } finally { $ErrorActionPreference = $old } }
function G { param([string]$Dir) $a = $args; & git -C $Dir @a; if ($LASTEXITCODE) { throw "git $($a -join ' ') failed in $Dir" } }

# 1. repo state + version
$repo = $cfg.repo
G $repo fetch -q
if (G $repo status --porcelain) { throw "$repo has uncommitted changes - commit them first" }
$head = (G $repo rev-parse HEAD).Trim()
if ($head -ne (G $repo rev-parse origin/main).Trim()) { throw "$repo main is not pushed (local and GitHub differ)" }
$ver = [regex]::Match((Get-Content (Join-Path $repo $cfg.versionFile) -Raw), $cfg.versionRegex).Groups[1].Value
if (-not $ver) { throw "version not found in $($cfg.versionFile)" }
G $rel pull -q
$latestPath = "$rel\latest.json"
$latest = if (Test-Path $latestPath) { Get-Content $latestPath -Raw | ConvertFrom-Json } else { [pscustomobject]@{ apps = [pscustomobject]@{} } }
$prev = $latest.apps.$App
if ($prev -and ([version]$prev.version -ge [version]$ver)) { throw "$($cfg.name) $ver is not newer than the released $($prev.version) - bump the version first" }

# 2. tag
$tag = "v$ver"
$tc = Quiet { git -C $repo rev-list -n 1 $tag }; $tagCommit = $tc.out
if ($tc.ok -and $tagCommit) {
  if ($tagCommit.Trim() -ne $head) { throw "tag $tag already exists on another commit - bump the version" }
} else { G $repo tag $tag; G $repo push -q origin $tag }

# 3. build
if (-not $SkipBuild) { & powershell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $repo $cfg.build); if ($LASTEXITCODE) { throw 'build failed' } }
$inst = Join-Path $repo ($cfg.installer -replace '\{v\}', $ver)
if (-not (Test-Path $inst)) { throw "installer not found: $inst" }
$sha = (Get-FileHash $inst -Algorithm SHA256).Hash
# extra files published with the release (e.g. the Otoscopy Cliniko key setup) - not installed by WA Updater
$extras = @($cfg.extra | Where-Object { $_ } | ForEach-Object { $p = Join-Path $repo ($_ -replace '\{v\}', $ver); if (-not (Test-Path $p)) { throw "extra file not found: $p" }; $p })

# 4. GitHub release (installers only)
$relTag = "$App-v$ver"
if ((Quiet { gh release view $relTag --repo Bennel01/wa-releases }).ok) { throw "release $relTag already exists in wa-releases" }
& gh release create $relTag $inst @extras --repo Bennel01/wa-releases --title "$($cfg.name) $ver" --notes "Built from $($cfg.github) $tag ($($head.Substring(0,7))). SHA-256 $sha"
if ($LASTEXITCODE) { throw 'gh release create failed' }
$url = "https://github.com/Bennel01/wa-releases/releases/download/$relTag/$([IO.Path]::GetFileName($inst))"

# 5. latest.json + signature
$entry = [ordered]@{ name = $cfg.name; version = $ver; url = $url; sha256 = $sha; detect = $cfg.detect; busy = $cfg.busy; silent = $cfg.silent; released = (Get-Date).ToString('s'); commit = $head }
$apps = [ordered]@{}
foreach ($p in $latest.apps.PSObject.Properties) { $apps[$p.Name] = $p.Value }
$apps[$App] = $entry
$out = [ordered]@{ feed = 'WA software releases (signed). Do not edit by hand - use tools\release.ps1.'; updated = (Get-Date).ToString('s'); apps = $apps }
$json = ($out | ConvertTo-Json -Depth 6)
[IO.File]::WriteAllText($latestPath, $json, (New-Object Text.UTF8Encoding $false))
& powershell -NoProfile -ExecutionPolicy Bypass -File "$PSScriptRoot\sign.ps1" -File $latestPath
if ($LASTEXITCODE) { throw 'signing failed' }
G $rel add latest.json latest.json.sig
G $rel commit -q -m "$($cfg.name) $ver"
G $rel push -q
"RELEASED $($cfg.name) $ver  ($relTag, sha256 $($sha.Substring(0,16)))"
# 6. the WA Control Centre Clinic Software page (if this fails, the release itself is done: re-run publish-catalogue.js)
& node "$PSScriptRoot\publish-catalogue.js" $App
if ($LASTEXITCODE) { Write-Warning "Clinic Software page not updated - run: node $PSScriptRoot\publish-catalogue.js $App" }
