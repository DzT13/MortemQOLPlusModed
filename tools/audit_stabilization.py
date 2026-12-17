"""Replay the pinned b938a9e archive against the local Linux release library."""
from collections import Counter
import ctypes as ct
import json
from math import ceil, isclose
from pathlib import Path

from import_stabilization import Archive, MIXED, BROKEN

LIB = ct.CDLL('engine/target/release/libmortemqol_engine.so')
SUITES = {'broken': 25, 'focused': 10, 'parity': 20, 'polychrome-probe-v2': 4,
          'regression-replay-v2': 53}
DIMS = ('score', 'money', 'legality')


def predict(r):
    data = json.dumps(dict(snapshot=r['snapshot'], play=r['play'])).encode()
    out = ct.create_string_buffer(2**20)
    n = ct.c_size_t()
    assert LIB.mqol_score(data, len(data), out, len(out), ct.byref(n)) == 1
    return json.loads(out.raw[:n.value])


def latencies(values, total=None):
    values = sorted(values)
    total = total or len(values)
    def quantile(q):
        i = ceil(total*q) - 1 - (total - len(values))
        return round(values[i], 2) if i >= 0 else '<1000'
    return [total, *map(quantile, (.5, .95, .99, 1))]


def close(x, y):
    return isclose(x, y, rel_tol=1e-9, abs_tol=1e-9)


def compare(p, v, dim):
    if dim == 'legality':
        assert p['legal'] == v['actual_legal']
        return 'point'
    prefix = '' if dim == 'score' else 'money_'
    actual = v['actual_' + dim]
    if close(p[prefix+'expected'], actual):
        return 'point'
    lo, hi = p[prefix+'floor'], p[prefix+'ceiling']
    def inside(x):
        return lo <= x <= hi or close(x, lo) or close(x, hi)
    if inside(actual):
        return 'range'
    rewards = [t['event']['on_dissolve_dollars'] for t in p['transitions']
               if t.get('event', {}).get('action') == 'dissolve_and_transfer']
    if dim == 'money':
        for i, reward in enumerate(rewards, 1):
            if inside(actual - i * reward):
                return f'outside/{i} possible dissolves'
    return 'outside'


def causes(p, dim):
    result = []
    for tag in p['approximate']:
        if tag == 'hidden_joker':
            result.append('missing/hidden Joker')
        elif dim == 'legality':
            continue
        elif tag == 'reshuffled_gold_sticker':
            result.append('conservative/Gold callback')
        elif tag == 'reshuffled_polychrome_runtime_mult' and dim == 'score':
            result.append('missing/runtime Mult')
        elif tag == 'reshuffled_infected_dissolve_money' and dim == 'money':
            result.append('transition/Infected')
        elif tag == 'unknown_secured_vampire_count' and dim == 'score':
            result.append('conservative/Secured Vampire')
        elif tag == 'wild_budget':
            result.append('stochastic/sampled Wild')
        elif tag == 'reshuffled_wild_card' and p['wild_model'] == "no_joint_distribution":
            result.append('stochastic/mixed Wild')
    return sorted(result)


def structured(a, d, n):
    assert f'PASS\nCOMPLETE reason=complete cases={n} passed={n} failed=0' in a.raw(d+'/complete').decode()
    selected, submitted = set(), {}
    for row in a.rows(d, 'bindings'):
        if row["phase"] == "recommendation":
            continue
        if row['phase'] == 'selected':
            selected.add(row['case'])
            p = predict(row)
            old = row['prediction']
            for key in ('hand', 'legal', 'scored', 'within_play_limit', 'confidence'):
                assert p[key] == old[key], (d, row['case'], key)
            for key in ('expected', 'money_expected', 'floor', 'ceiling', 'money_floor', 'money_ceiling'):
                assert close(p[key], old[key]), (d, row['case'], key)
        else:
            key = (row['case'], row['play_id'], row['snapshot_id'])
            if row['phase'] == 'submitted':
                submitted[key] = row
            else:
                assert row['phase'] == 'settled'
                yield submitted.pop(key), row['verification']
    assert not submitted and len(selected) == n


def main():
    a = Archive()
    sessions = [*SUITES, *a.sessions]
    logs = {(name.rsplit('/', 1)[0], r['play_id'], r['dimension'])
            for name in a.names if name.endswith('/unsupported.jsonl')
            for r in a.rows(name.rsplit('/', 1)[0], 'unsupported')}
    assert len(logs) == 235
    rows, changes, audit = [], [], {}
    joint, large = Counter(), Counter()
    for d in sessions:
        before, after, statuses = Counter(), Counter(), Counter()
        timing = {}
        if d in SUITES:
            pairs = structured(a, d, SUITES[d])
        else:
            plays = list(a.rows(d, 'plays'))
            pairs = zip(a.rows(d, 'submitted'), (r['verification'] for r in plays), strict=True)
            summary = json.loads(a.raw(d+'/summary.json'))
            slow = [r['ms'] for r in a.rows(d, 'slow')]
            assert summary['target']['slow_ms'] == 1000 and all(ms >= 1000 for ms in slow)
            assert len(plays) == summary['hands']
            probes = Counter(r['format_probe'] for r in a.rows(d, 'events') if 'format_probe' in r)
            assert probes == {'0': len(plays)}
            polls = latencies(slow, summary['search']['samples'])
            polls[-1] = round(summary['search']['peak_ms'], 2)
            timing = dict(plays=latencies([r['search_ms'] for r in plays if 'search_ms' in r]),
                          polls=polls, slow=len(slow))
            print(d, timing)
        for r, v in pairs:
            pid, old, s = r['play_id'], r['prediction'], r['snapshot']
            assert pid == v['play_id'] and r['snapshot_id'] == v['snapshot_id']
            p = predict(r)
            if d not in SUITES and v['actual_score'] > 2**31 - 1:
                assert float(v['raw_score']) == v['actual_score']
                large[d] += 1
            if v['joint'] == 'observed':
                assert any(close(x, v['actual_score']) and close(y, v['actual_money'])
                           for x, y in p['wild_outcomes']), (d, pid)
                joint[d] += 1
            if 'hidden_joker' not in p['approximate']:
                assert p['hand'] == v['hand'] and p['scored'] == v['actual_scored'], (d,pid)
            if d in SUITES:
                for k in ('expected','floor','ceiling','money_expected','money_floor','money_ceiling'):
                    assert close(p[k], old[k]), (d,pid,k)
            for dim in DIMS:
                was, now = old['confidence'][dim], p['confidence'][dim]
                status = compare(p, v, dim)
                before[dim+'/'+was] += 1
                after[dim+'/'+now] += 1
                statuses[dim+'/'+now+'/'+status] += 1
                if now == 'deterministic':
                    assert status == 'point', (d,pid,dim,status)
                if now == 'estimate':
                    assert status in ('point','range'), (d,pid,dim,status)
                if dim != 'legality':
                    key = 'expected' if dim == 'score' else 'money_expected'
                    if not close(old[key], p[key]):
                        assert status == 'point' and dim == 'score'
                        changes.append(pid)
                if was != 'unsupported':
                    assert now == was, (d,pid,dim,was,now)
                    continue
                logged = (d,pid,dim) in logs
                logs.discard((d,pid,dim))
                causes_now = causes(p, dim)
                assert now != 'unsupported' or causes_now, (d,pid,dim,p['approximate'],p['wild_model'])
                rows.append(dict(session=d, play=pid, case=r.get('case'), dimension=dim,
                    diagnostic=logged, tags=old['approximate'], current=now, result=status,
                    causes=causes_now, jokers=[j.get('key') for j in s['jokers'] if not j.get('hidden')],
                    gold=[j['key'] for j in s['jokers'] if j.get('stake')=='gold'
                          and not j.get('debuff') and not j.get('hidden')]))
        print(d, sum(after.values())//3, dict(after))
        expected = SUITES[d] - int(d == 'regression-replay-v2') if d in SUITES else len(plays)
        assert sum(after.values()) == 3 * expected
        audit[d] = dict(before=before, after=after, results=statuses, joint=joint[d],
                        large_scores=large[d], timing_ms=timing)
    print('observed joint outcomes', sum(joint.values()), 'large scores', sum(large.values()))
    assert not logs, logs
    assert changes == [BROKEN[5:]+'-'+str(i) for i in (5,81,94)] + [
        '20261216-121220-2731-17', MIXED[5:]+'-758'], changes
    for name, subset in [('mixed', [r for r in rows if r['session']==MIXED]), ('all', rows)]:
        audit[name] = dict(
            interactions=Counter(r['dimension']+'+'+'+'.join(sorted(r['tags'])) for r in subset),
            causes=Counter(r['dimension']+'/'+c for r in subset for c in r['causes']),
            owners=Counter(j for r in subset for j in set(r['gold'])),
            exposure=Counter(j for r in subset for j in set(r['jokers'])))
    Path('docs/coverage_b93.json').write_text(json.dumps(audit, indent=2, sort_keys=True)+'\n')
    with open('docs/unsupported_b93.jsonl','w') as out:
        for r in rows:
            print(json.dumps(r, separators=(',',':')),file=out)


if __name__ == '__main__':
    main()
