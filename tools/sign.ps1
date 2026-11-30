# Signs a file with the WA release key (RSA-3072, SHA-256) and writes <file>.sig (base64), then verifies it with the
# public key in keys\wa-release-public.xml. The private key is DPAPI-protected for Lee's Windows login on LEE-PC
# (%USERPROFILE%\.wa-release\signing-key.bin) and never leaves that PC. Verify-only: -Verify.
param([Parameter(Mandatory = $true)][string]$File, [switch]$Verify)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Security
$data = [IO.File]::ReadAllBytes($File)
$pub = Get-Content (Join-Path (Split-Path $PSScriptRoot -Parent) 'keys\wa-release-public.xml') -Raw
function NewRsa { $r = New-Object Security.Cryptography.RSACryptoServiceProvider((New-Object Security.Cryptography.CspParameters 24)); $r.PersistKeyInCsp = $false; $r }
if (-not $Verify) {
  $kf = Join-Path $env:USERPROFILE '.wa-release\signing-key.bin'
  if (-not (Test-Path $kf)) { throw "signing key not found ($kf) - releases can only be signed on LEE-PC" }
  $priv = [Text.Encoding]::UTF8.GetString([Security.Cryptography.ProtectedData]::Unprotect([IO.File]::ReadAllBytes($kf), [Text.Encoding]::UTF8.GetBytes('wa-release-signing/v1'), 'CurrentUser'))
  $rsa = NewRsa; $rsa.FromXmlString($priv); $priv = $null
  $sig = $rsa.SignData($data, (New-Object Security.Cryptography.SHA256CryptoServiceProvider)); $rsa.Clear()
  [IO.File]::WriteAllText("$File.sig", [Convert]::ToBase64String($sig))
}
$sig = [Convert]::FromBase64String((Get-Content "$File.sig" -Raw).Trim())
$v = NewRsa; $v.FromXmlString($pub)
if (-not $v.VerifyData($data, (New-Object Security.Cryptography.SHA256CryptoServiceProvider), $sig)) { throw 'signature does not verify' }
"signature OK: $File"
