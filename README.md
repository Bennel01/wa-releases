# WA software releases

Finished installers for the Wickersley Audiology clinic software, and the signed list of the latest versions.
**No source code and no keys live here.** The source is in private repos; this repo is public so clinic PCs can update without a GitHub login.

- `latest.json`: the latest version of each app, with the download URL and SHA-256 of its installer.
- `latest.json.sig`: an RSA-SHA256 signature of `latest.json`, made with the WA release key.
- `keys/wa-release-public.xml`: the public half of that key. The same key is built into WA Updater.

## How clinic PCs update
WA Updater runs as a SYSTEM scheduled task at start-up and every 2 hours.
1. It downloads `latest.json` and its signature, and refuses everything if the signature doesn't match.
2. For each app installed on the PC: if a newer version is listed and the app (and Noah, for WA Tools) is closed, it downloads the installer, checks the SHA-256 and installs it silently.
3. Log: `C:\ProgramData\WA Updater\logs\`; last result: `C:\ProgramData\WA Updater\status.json`.

## Releasing (LEE-PC only)
```powershell
powershell -File C:\Projects\wa-releases\tools\release.ps1 -App wa-tools
```
The app's repo must be committed and pushed, with its version bumped. The script tags, builds, uploads, updates and signs `latest.json`, and pushes. Apps are listed in `apps.json`.

The private signing key is DPAPI-protected for Lee's login on LEE-PC (`%USERPROFILE%\.wa-release\signing-key.bin`). If it is ever lost, make a new key pair, put the new public key in WA Updater and here, and reinstall WA Updater on each PC.
