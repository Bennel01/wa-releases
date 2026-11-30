// Publishes a released app's installer(s) to the WA Control Centre "Clinic Software" page (run on LEE-PC).
//   node publish-catalogue.js <appId>          (release.ps1 calls this after every release)
// Reads the released version + SHA-256 from latest.json and the catalogue card names from apps.json ("catalogue").
// For each file: SFTP to the NAS share's .incoming folder on vm-apps, then on vm-apps: check the share marker and
// the SHA-256, move the file into the card's folder (the previous file is removed - the page keeps no history, as
// designed), and update data/software/catalogue.json the same way the page does (rolling backup, atomic write).
// Cards that don't exist yet are created in "Clinic software".
const path = require('path'), fs = require('fs'), os = require('os'), crypto = require('crypto');
const { Client } = require('C:/Projects/cosmos-tools/node_modules/ssh2');
const REL = path.join(__dirname, '..');
const id = process.argv[2];
const apps = JSON.parse(fs.readFileSync(path.join(REL, 'apps.json'), 'utf8'));
const latest = JSON.parse(fs.readFileSync(path.join(REL, 'latest.json'), 'utf8'));
const cfg = apps[id], rel = latest.apps && latest.apps[id];
if (!cfg || !rel) { console.error('unknown or unreleased app: ' + id); process.exit(1); }
if (!cfg.catalogue || !cfg.catalogue.length) { console.log('no catalogue cards for ' + id); process.exit(0); }
const v = rel.version;
const files = cfg.catalogue.map(c => {
  const rp = c.file === 'installer' ? cfg.installer : cfg.extra[+c.file.replace('extra', '')];
  const local = path.join(cfg.repo, rp.replace('{v}', v));
  if (!fs.existsSync(local)) { console.error('file not found: ' + local); process.exit(1); }
  const sha = crypto.createHash('sha256').update(fs.readFileSync(local)).digest('hex');
  if (c.file === 'installer' && sha.toLowerCase() !== String(rel.sha256).toLowerCase()) { console.error('local installer differs from the released one - not publishing'); process.exit(1); }
  return { card: c.name, notes: c.notes || '', local, name: path.basename(local), sha, part: '.incoming/rel-' + crypto.randomBytes(6).toString('hex') + '.part' };
});

const SHARE = '/srv/cosmos/applications/wa-clinic-software';
const REMOTE_PY = String.raw`
import json, os, sys, hashlib, shutil, datetime, secrets
SHARE = '${SHARE}'; CAT = '/opt/cosmos/apps/wickersley/data/software/catalogue.json'; BAK = os.path.dirname(CAT) + '/backups'
job = json.loads(sys.stdin.read())
if not os.path.exists(SHARE + '/.wa-clinic-software'): print(json.dumps({'ok': False, 'error': 'share marker missing - NAS not mounted'})); sys.exit(1)
cat = json.load(open(CAT)); E = cat['entries']; now = datetime.datetime.now(datetime.timezone.utc).strftime('%Y-%m-%dT%H:%M:%S.000Z'); out = []
for f in job['files']:
    part = SHARE + '/' + f['part']
    h = hashlib.sha256()
    with open(part, 'rb') as fh:
        for b in iter(lambda: fh.read(1 << 20), b''): h.update(b)
    if h.hexdigest() != f['sha']: os.unlink(part); print(json.dumps({'ok': False, 'error': 'checksum mismatch on ' + f['name']})); sys.exit(1)
    e = next((x for x in E if x.get('name') == f['card']), None)
    if e is None:
        e = {'id': 'sw' + secrets.token_hex(6), 'section': 'clinic', 'maker': '', 'name': f['card'], 'notes': f['notes'], 'version': '', 'kind': 'file', 'url': '',
             'order': max([x.get('order', 0) for x in E if x.get('section') == 'clinic'] + [100]) + 1, 'hidden': False, 'file': None, 'createdAt': now, 'createdBy': 'release (LEE-PC)'}
        E.append(e)
    d = SHARE + '/' + e['id']; os.makedirs(d, exist_ok=True)
    dest = d + '/' + f['name']; os.replace(part, dest)
    old = (e.get('file') or {}).get('stored')
    if old and old != f['name'] and os.path.exists(d + '/' + old): os.unlink(d + '/' + old)
    e['file'] = {'name': f['name'], 'stored': f['name'], 'size': os.path.getsize(dest), 'sha256': f['sha'], 'uploadedAt': now, 'uploadedBy': 'release (LEE-PC)'}
    e['version'] = job['version']; e['updatedAt'] = now; e['updatedBy'] = 'release (LEE-PC)'
    out.append(f['card'] + ' ' + job['version'] + ' (' + f['name'] + ')')
os.makedirs(BAK, exist_ok=True)
stamp = datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%d-%H%M%S%f')[:-3]
shutil.copyfile(CAT, BAK + '/catalogue-' + stamp + '.json')
tmp = CAT + '.tmp-release'; json.dump(cat, open(tmp, 'w'), indent=2); os.chmod(tmp, 0o644); os.replace(tmp, CAT)
print(json.dumps({'ok': True, 'published': out}))
`;

const conn = new Client();
conn.on('ready', () => conn.sftp((e, sftp) => {
  if (e) { console.error('SFTP: ' + e.message); process.exit(1); }
  let i = 0;
  const next = () => {
    if (i < files.length) {
      const f = files[i++];
      return sftp.fastPut(f.local, SHARE + '/' + f.part, err => { if (err) { console.error('upload ' + f.name + ': ' + err.message); process.exit(1); } next(); });
    }
    const py = '/tmp/wa-publish-' + crypto.randomBytes(4).toString('hex') + '.py';
    return sftp.writeFile(py, REMOTE_PY, werr => { if (werr) { console.error('script: ' + werr.message); process.exit(1); }
    conn.exec('python3 ' + py + '; rc=$?; rm -f ' + py + '; exit $rc', (err, st) => {
      if (err) { console.error(err.message); process.exit(1); }
      let out = '';
      st.on('data', d => out += d).stderr.on('data', d => process.stderr.write(d));
      st.on('close', code => { conn.end(); console.log(out.trim()); process.exit(code || 0); });
      st.end(JSON.stringify({ version: v, files: files.map(f => ({ card: f.card, notes: f.notes, name: f.name, sha: f.sha, part: f.part })) }));
    });
    });
  };
  next();
})).connect({ host: '192.168.1.36', username: 'lee', privateKey: fs.readFileSync(path.join(os.homedir(), '.ssh', 'id_cosmos')) });
