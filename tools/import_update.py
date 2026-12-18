"""Extract the relevant unmodified records from the 193feac Windows archive."""
import io
import json
import subprocess
import zipfile
from pathlib import Path

sha = 'dddfa2196019f668f22f9fd4f31b68ac20b3c67f'
path = sha + ':debug/soak-test-update/reshuffled-parity-results-update.zip'
z = zipfile.ZipFile(io.BytesIO(subprocess.check_output(['git','show',path])))
assert z.testzip() is None
dest = Path('engine/tests/live_193')
dest.mkdir(exist_ok=True)
for name in z.namelist():
    parts = name.replace('\\','/').split('/')
    file = parts[-1]
    raw = z.read(name)
    if parts[0]=='focused' and file=='autoplay.log':
        trace = [l for l in raw.splitlines() if b'ox_seltzer' in l or b'polychrome_red_seal' in l]
        (dest/'focused.trace').write_bytes(b'\n'.join(trace)+b'\n')
    if (parts[0], file) not in {('focused','observations.jsonl'), ('soak','unsupported.jsonl'),
                                ('soak','error.jsonl'), ('soak','search.jsonl')}:
        continue
    records = raw.splitlines()
    if file=='search.jsonl':
        records = records[-1:]
    for line in records:
        row=json.loads(line)
        snap=row.get('snapshot',row.get('request'))
        assert all(set(c)<= {'id','hidden'} for c in snap['hand'] if c.get('hidden'))
    (dest/file).write_bytes(b'\n'.join(records)+b'\n')
