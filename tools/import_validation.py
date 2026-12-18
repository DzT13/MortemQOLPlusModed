"""Rebuild d96dc1d Windows controls from the pinned debug branch archive."""
import collections
import hashlib
import io
import json
import subprocess
import zipfile
from pathlib import Path

source = '3190560c80be50da7fd916a9c0c6f9bd09005c73'
path = source + ':debug/parity-validation-d96dc1d/parity-validation-d96dc1d.zip'
blob = subprocess.check_output(['git', 'show', path])
assert hashlib.sha256(blob).hexdigest() == '9e0e335d4a433367c58076fd8d98937593f565aa31c9747f69ab8a4cf602cd78'
archive = zipfile.ZipFile(io.BytesIO(blob))
assert archive.testzip() is None
files = {n.replace('\\', '/'): n for n in archive.namelist()}
dest = Path('engine/tests/live_d96')
dest.mkdir(exist_ok=True)
mixed = '20261216-075409-2731'
matrix = '20261216-073726-2731'


def rows(name, session=mixed):
    with archive.open(files[f'soak/{session}/{name}.jsonl']) as stream:
        for line in stream:
            yield json.loads(line)


def write(name, records):
    with (dest / (name + '.jsonl')).open('w') as out:
        for record in records:
            print(json.dumps(record, separators=(',', ':'), ensure_ascii=False), file=out)


def joined(session):
    moves = collections.defaultdict(lambda: {'scheduled': [], 'emplaced': []})
    for e in rows('events', session):
        if not e.get("play_id"):
            continue
        assert e["play_id"] == f"{session}-{e['index']}"
        if e['event'] == 'schedule' and e.get('from') == 'hand' and e['to'] == 'play':
            moves[f"{session}-{e['index']}"]['scheduled'].append(e['card']['object'])
        if e['event'] == 'emplace' and e['area'] == 'play':
            moves[f"{session}-{e['index']}"]['emplaced'].append(e['after']['object'])
    for b, sub, p in zip(rows('bindings', session), rows('submitted', session),
                         rows('plays', session), strict=True):
        pid = p['play_id']
        v = p['verification']
        assert pid == sub['play_id'] == v['play_id'] == f"{session}-{b['hand']['index']}"
        assert b['snapshot_id'] == pid + '/search'
        assert p['snapshot_id'] == sub['snapshot_id'] == v['snapshot_id'] == pid + '/submitted'
        assert b['selected'] == sub['snapshot'] and sub['play'] == p['play'], pid
        assert all(set(c) <= {'id', 'hidden'} for c in sub['snapshot']['hand'] if c.get('hidden'))
        assert moves[pid]["scheduled"] == moves[pid]["emplaced"] == p["play"], pid
        yield dict(**sub, **moves[pid], search_id=b['snapshot_id'],
                   changed=b['request'] != b['selected'], verification=v)


if __name__ == '__main__':
    base = list(joined(matrix))
    assert len(base) == 96 and all(r['verification'][k] == 'match' for r in base for k in ('score','money'))
    plays = {r['play_id']: r for r in joined(mixed)}
    assert len(plays) == 1000
    for file, count, distinct in [('verify',45,44), ('verify_approximate',21,15),
                                  ('verify_hand',32,32), ('unsupported',200,138)]:
        diagnostics = list(rows(file))
        assert len(diagnostics) == count and len({d['play_id'] for d in diagnostics}) == distinct
        for d in diagnostics:
            # Lossless factoring of common inputs across dimensions.
            r = plays[d['play_id']]
            for k in ('play_id','snapshot_id','snapshot','play','balance','prediction'):
                assert d.pop(k) == r[k], (r['play_id'], k)
            r.setdefault('diagnostics', []).append(dict(file=file, **d))
    controls = [r for r in plays.values() if 'diagnostics' in r]
    assert len(controls) == 193
    write('plays', controls)
    slow = sorted(rows('bindings'), key=lambda b: -b['hand'].get('search_ms', 0))
    write('slow', slow[:3])
