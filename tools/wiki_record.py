# Memory Wiki record for WA software releases / auto-update. Runs ON Hermes (token lives there). Keep conversation_id stable.
import json, urllib.request, urllib.error
token = open('/root/memory-wiki/.record-token').read().strip()
payload = {
    "conversation_id": "wa-software-releases-20261130",
    "title": "WA software releases + automatic updates (signed GitHub feed, WA Updater)",
    "summary": (
        "Every WA-branded app (WA Tools, WA Scribe, WA Otoscopy + Cliniko key setup, WA Audiometer) gets one release process "
        "and clinic PCs at Wickersley and Armthorpe update themselves from a signed public GitHub feed (Bennel01/wa-releases), "
        "so updates work when LEE-PC is off. 30 Nov 2026: feed, release/sign tools and WA Updater 1.0.0 built; WA Tools 1.1.4 released."
    ),
    "details": (
        "Decisions (Lee 30 Nov): automatic updates; updates from GitHub not LEE-PC; Wickersley/Armthorpe separate, LEE-PC shared only for WA Scribe "
        "transcription (data kept apart per practice; short processor note + DPIA line each, Lee owns both); Clinic Software page auto-updates on release. "
        "Design: source repos stay private; public wa-releases holds installers only + latest.json signed RSA-3072/SHA-256 (private key DPAPI on LEE-PC "
        "%USERPROFILE%/.wa-release, public key compiled into WA Updater). WA Updater = SYSTEM tasks (2-hourly + start-up), verifies signature then per app: "
        "skip if not installed / up to date / app or Noah open, else download, SHA-256 check, silent install; self-update via delayed detached installer. "
        "release.ps1 refuses dirty/unpushed repos and non-newer versions, tags, builds, gh release create, signs, pushes. GOTCHA: latest.json must be "
        "-text in .gitattributes or git CRLF conversion breaks the signature. GOTCHA: WA Tools Inno installer looped forever on its 'close Noah' MsgBox in "
        "/SUPPRESSMSGBOXES mode - fixed (commit 3ab2567, next release). Tests: live feed verified; download+sha OK; wrong sha rejected; tampered feed rejected. "
        "Next: install WA-Updater-Setup-1.0.0 on PCs; onboard Otoscopy/Scribe/Audiometer; Clinic Software page publish; WA Clinic Kit; per-PC enrolment; key backup. "
        "Docs: Project-Cosmos docs/WA_Software_Releases.md. "
        "STAGE 2 (30 Nov 20:30): released wa-otoscopy-v1.2.0 (build version check, AForge 2.2.5 compile refs in lib/ref - runtime still loads Firefly Pro AForge via AssemblyResolve; Cliniko key setup as extra release file) and wa-scribe-v1.1.0 (per-user Inno installer, /quit refused while recording, SELF-UPDATES from the signed feed only while not recording - SYSTEM WA Updater skips it; round-trip install/quit/uninstall tested). Clinic Software page auto-published by release.ps1 step 6 (publish-catalogue.js: SFTP to NAS .incoming, sha check, move into card folder, catalogue.json rolling backup + atomic write); WA Scribe + WA Updater cards created. WA Audiometer not onboarded (no installer yet). Next: Lee installs WA Updater on PCs + WA Scribe 1.1.0 on work PC; WA Clinic Kit + enrolment (needs Tailscale tagged auth key)."
    ),
    "stage3": "STAGE 3 (30 Nov 20:45): Tailscale policy tag:clinic -> 100.68.49.90:8765 only (+policy tests; DadFlix untouched); auth key WAClinicKit (reusable, tag:clinic, 90d, in vault only). WA Scribe service: POST /v1/enrol with per-practice codes (WA-/AA-), per-PC revocable tokens (sha256 in DPAPI devices.bin), recordings tagged by practice and isolated (404 across practices), legacy token = WA, 5-fail lockout; scribe-admin.cmd devices|revoke|codes (run outside Claude app: DPAPI/AppData virtualisation); test_enrol.py 13/13. Recorder 1.2.0 /enrol exit codes + /reload. WA Updater 1.1.0 --install/--fetch. WA Clinic Kit 1.0.0 (Inno admin; practice/apps/keys pages; nothing secret stored; Tailscale join via auth-key file; WA Tools/Otoscopy via --install; Scribe via --fetch + ExecAsOriginalUser install + enrol). Not yet run end to end on a clinic PC.",
    "stage4": "30 Nov 21:10: enrolment codes moved into Vaultwarden (Claude collection) by vault_save file+regex (never shown in chat), Desktop file wiped; WA release signing key backed up to the vault as a secure note; send_later reminder 28 Feb 2027 20:00 to renew Tailscale key WAClinicKit.",
    "subjects": ["milestones", "wickersley-audiology", "wa-tools", "releases"]
}
for k in [k for k in payload if k.startswith('stage')]:
    payload['details'] += ' ' + payload.pop(k)
req = urllib.request.Request('http://127.0.0.1:9121/api/record', data=json.dumps(payload).encode(), method='POST',
    headers={'Content-Type': 'application/json', 'Authorization': 'Bearer ' + token})
try:
    r = urllib.request.urlopen(req, timeout=20); print('OK', r.status, r.read().decode()[:300])
except urllib.error.HTTPError as e:
    print('HTTPERR', e.code, e.read().decode()[:300])
