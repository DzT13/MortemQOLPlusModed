"""Replay the f4a721c Broken-only Windows run against the fixture and native engine."""
from copy import deepcopy
import hashlib
import io
import json
import re
import subprocess
import zipfile

from audit_8c6 import DLL, replay

SOURCE = 'dbcc8522e35652464b4fbbef9c6171abbd8b93e3'
PATH = 'debug/parity-validation-8c6d63e/broken-validation-f4a721c.zip'
SHA256 = '143b646db2a98d53c3b8e8a4e15dede2310e8185a8e40ecb49e2bfcfcb3b2eae'
COMMIT = 'f4a721ca7a1dcd109df2fdb2c906e7bdfd887e3b'


def check_case(case, bindings, observations, events):
    selected, submitted, settled = bindings
    name = case['name']
    assert [r['phase'] for r in bindings] == ['selected', 'submitted', 'settled']
    assert all(r['case'] == name and r['engine'] == dict(engine_commit=COMMIT, dll_sha256=DLL)
               for r in bindings)
    v = settled['verification']
    for key in ('play_id', 'snapshot_id'):
        assert submitted[key] == settled[key] == v[key]
    snapshot = deepcopy(selected['snapshot'])
    assert snapshot['reshuffled']['enabled'] and snapshot['reshuffled']['runtime']['everything_glass']
    if name == 'enter_bonus':
        # Only the empty Joker area's capacity refreshed between these snapshots.
        assert not snapshot['jokers'] and snapshot['reshuffled']['runtime']['joker_limit'] == 1
        snapshot['reshuffled']['runtime']['joker_limit'] = 8
    assert snapshot == submitted['snapshot']
    hand = selected['snapshot']['hand']
    assert hand == submitted['snapshot']['hand'] and len(hand) == len(case['cards'])
    play = [hand[i-1]['id'] for i in case['play']]
    assert len(set(play)) == len(play) and all(r['play'] == play for r in bindings)
    p = replay(submitted)
    assert replay(selected) == p
    assert p['within_play_limit'] and all(p['confidence'][k] == 'deterministic'
                                          for k in ('score', 'money', 'legality'))
    assert p['hand'] == v['hand'] == case['expect']['hand']
    assert p['legal'] == v['actual_legal'] == case['expect']['legal']
    assert p['scored'] == v['actual_scored']
    if 'scored' in case['expect']:
        assert p['scored'] == [hand[i-1]['id'] for i in case['expect']['scored']]
    assert all(v[k] == 'match' for k in ('submission', 'legality', 'hand_result', 'scoring_cards', 'score', 'money'))
    score, money = observations
    assert [score['dimension'], money['dimension']] == ['score', 'money']
    for r in observations:
        assert r['reason'] == 'match' and r['actual_play'] == play
        assert all(r[k] == submitted[k] for k in ('play_id', 'snapshot_id', 'snapshot', 'play', 'prediction'))
        assert r['actual_scored'] == p['scored'] and r['actual_hand'] == p['hand']
        assert r['actual_legal'] == p['legal'] and r['raw_score'] == v['raw_score']
    assert score['actual'] == money['actual_score'] == v['actual_score'] == p['expected'] == case['live_expected']
    assert money['actual_money'] == v['actual_money'] == p['money_expected'] == case['live_money']

    trace = [e for e in events if e.get('case') == name]
    assert not any(e['phase'] == 'setup_done' and e.get('to') == 'hand' for e in trace)
    schedules = [e for e in trace if e['event'] == 'schedule' and e['to'] == 'play']
    moves = [e for e in trace if e['event'] == 'emplace' and e['area'] == 'play']
    assert [e['card']['object'] for e in schedules] == play
    assert [e['after']['object'] for e in moves] == play
    for i, (schedule, move, view) in enumerate(zip(schedules, moves, p['scoring_entry'], strict=True)):
        before, after = move['before'], move['after']
        assert schedule['play_id'] == move['play_id'] == v['play_id']
        assert schedule['from'] == 'hand' and schedule['drawing'] == 0 and not schedule.get('queued')
        assert before['object'] == after['object'] == view['id']
        card = case['cards'][case['play'][i]-1]
        assert before['center'] == card.get('enh', 'c_base')
        assert after['center'] == view['enh'] == ('m_bonus' if name == 'secured' else 'm_glass')
        assert after['debuff'] == view['debuff'] == (name == 'steel_loses_immunity')
        assert before['debuff'] == (name == 'wild_clears_debuff')
        assert (before['suit'], before['rank']) == (after['suit'], after['rank'])
    last, = [e for e in trace if e['event'] == 'last_score']
    rounds = [e for e in trace if e['event'] == 'round_score']
    assert rounds and last['format_probe'] == '0'
    assert all(e['raw'] == v['raw_score'] and e['play_id'] == v['play_id'] for e in rounds + [last])
    assert float(v['raw_score']) == v['actual_score']
    return len(moves)


def main():
    if not __debug__:
        raise RuntimeError('Run without -O to enable validation')
    data = subprocess.check_output(['git', 'show', SOURCE + ':' + PATH])
    assert hashlib.sha256(data).hexdigest() == SHA256
    with zipfile.ZipFile(io.BytesIO(data)) as z:
        assert z.testzip() is None
        files = {k.replace('\\', '/'): z.read(k) for k in z.namelist()}
    build = dict(line.split('=', 1) for line in files['validation/build.txt'].decode('utf-8-sig').splitlines())
    assert build['commit'] == COMMIT and build['dll_sha256'] == DLL and build['suite'] == 'broken'
    assert files['validation/soak_build.lua'].decode().strip() == (
        f'return {{engine_commit="{COMMIT}", dll_sha256="{DLL}"}}')

    def read(name):
        return files['validation/broken/' + name].decode()

    for key in ('verify', 'verify_hand', 'verify_legality', 'verify_approximate', 'unsupported'):
        assert not read(key+'.jsonl')
    assert read('complete').startswith('PASS\nCOMPLETE reason=complete cases=25 passed=25 failed=0 '
                                       'assertions_failed=0 match=50 mismatch=0 approximate=0 ')
    cases = json.loads(subprocess.check_output([
        'luajit', '-e', 'print(dofile("src/json.lua").encode(dofile("tests/ingame/broken_cases.lua")))']))
    log = read('autoplay.log')
    names = [c['name'] for c in cases]
    assert len(set(names)) == len(names) == 25 and not re.search(r'^(ASSERT_FAIL|FAIL|FATAL)', log, re.M)
    for step in ('SETUP', 'SUBMIT', 'PLAY', 'LIVE_SCORE', 'LIVE_MONEY', 'PASS'):
        assert re.findall('^' + step + r' (\S+)', log, re.M) == names
    assert re.findall(r'^MOVEMENT phase=setup_done case=(\S+) .* wait=ready ', log, re.M) == names
    bindings, observations, events = [
        list(map(json.loads, read(k+'.jsonl').splitlines())) for k in ('bindings', 'observations', 'events')]
    assert len(bindings) == 75 and len(observations) == 50
    assert len({r['play_id'] for r in bindings[1::3]}) == 25
    entries = sum(check_case(c, bindings[3*i:3*i+3], observations[2*i:2*i+2], events)
                  for i, c in enumerate(cases))
    assert entries == 42
    print(f'{len(cases)} Broken settlements, {entries} ordered entries, {len(observations)} exact comparisons')


if __name__ == '__main__':
    main()
