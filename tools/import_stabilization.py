"""Recreate the b938a9e controls from the immutable owner validation ZIP."""
import hashlib
import io
import json
from pathlib import Path
import subprocess
import zipfile

SOURCE = '7bac72d9eecc9c019dd935ab162003b02a504f3f'
ENGINE = 'b938a9e08315040c473b1865004968b3c4f97918'
DLL = 'cf1ce2193efd41f927c98cdd1868dae23e53a32bba28a8c45bd748f02c7a301c'
ZIP = 'debug/parity-validation-b938a9e/parity-validation-b938a9e.zip'
DEST = Path('engine/tests/live_b93')
MIXED = 'soak/20261216-204343-2731'
BROKEN = 'soak/20261216-114047-2731'


class Archive:
    def __init__(self, source=SOURCE, path=ZIP, engine=ENGINE, dll=DLL,
                 sha256='99ede41c39fa5c457e580541e863d90b128452f053d6abcb60484dc30b5eb4f0'):
        blob = subprocess.check_output(['git', 'show', source + ':' + path])
        assert hashlib.sha256(blob).hexdigest() == sha256
        self.zip = zipfile.ZipFile(io.BytesIO(blob))
        assert self.zip.testzip() is None
        self.names = {n.replace('\\', '/'): n for n in self.zip.namelist()}
        self.sessions = sorted(n.rsplit('/', 1)[0] for n in self.names
                               if n.startswith('soak/') and n.endswith('/summary.json'))
        assert len(self.sessions) == 6
        for session in self.sessions:
            summary = json.loads(self.raw(session + '/summary.json'))
            assert summary['build'] == dict(engine_commit=engine, dll_sha256=dll)
            assert not any(summary[k] for k in ('errors','forced_restarts','stuck_recoveries'))

    def raw(self, path):
        return self.zip.read(self.names[path])

    def rows(self, session, name):
        path = f'{session}/{name}.jsonl'
        if path in self.names:
            with self.zip.open(self.names[path]) as stream:
                for line in stream:
                    yield json.loads(line)


def write(name, rows):
    with (DEST / name).open('w') as out:
        for row in rows:
            print(json.dumps(row, separators=(',', ':')), file=out)


def main():
    archive = Archive()
    DEST.mkdir(exist_ok=True)
    bad = list(archive.rows(BROKEN, 'verify'))
    assert [r['actual'] for r in bad] == [12, 7.5, 1265]
    submissions = {r['play_id']: r for r in archive.rows(BROKEN, 'submitted')}
    plays = {r['play_id']: r['verification'] for r in archive.rows(BROKEN, 'plays')}
    evidence = []
    for r in bad:
        pid = r['play_id']
        assert all(r[k] == submissions[pid][k] for k in ('play','snapshot','snapshot_id','prediction'))
        v = plays[pid]
        assert v['actual_score'] == r['actual'] and v['snapshot_id'] == r['snapshot_id']
        events = [e for e in archive.rows(BROKEN, 'events') if e.get('play_id') == pid]
        moves = [e for e in events if e['event']=='emplace' and e['area']=='play']
        assert [e['after']['object'] for e in moves] == r['play'] == r['actual_play']
        effects = [e for e in events if e['event'] in ('apply','calculate_joker','last_score')]
        calc = next(e for e in events if e['event']=='round_score')
        assert float(calc['raw']) == r['actual']
        evidence.append(dict(verification=v, moves=moves, effects=effects, calculation=calc))
    write('verify.jsonl', bad)
    write('trace.jsonl', evidence)
    # Top three mixed polls and the slowest all-upgrade Death poll.
    slow = sorted(archive.rows(MIXED, 'slow'), key=lambda x: -x['ms'])[:3]
    slow.append(max(archive.rows('soak/20261216-183559-2731', 'slow'), key=lambda x: x['ms']))
    write('slow.jsonl', slow)


if __name__ == '__main__':
    main()
