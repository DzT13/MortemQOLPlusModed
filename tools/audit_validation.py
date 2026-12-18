"""Replay the archived sessions with the release FFI. Run after import_validation.py."""
import ctypes as ct
import json
import math
from collections import Counter
from import_validation import joined, mixed, matrix, dest

dll = ct.CDLL('engine/target/release/libmortemqol_engine.so')
out = ct.create_string_buffer(1024 * 1024)


def score(r):
    data = json.dumps(dict(snapshot=r['snapshot'], play=r['play'])).encode()
    n = ct.c_size_t()
    assert dll.mqol_score(data, len(data), out, len(out), ct.byref(n)) == 1
    return json.loads(out.raw[:n.value])


def close(x, y):
    return isinstance(x, (float, int)) and math.isclose(x, y, rel_tol=1e-10, abs_tol=1e-10)


def compare(p, v, dim):
    a = v['actual_' + dim]
    key = 'money_' if dim == 'money' else ''
    if close(p[key+'expected'], a):
        return 'point'
    lo, hi = p[key+'floor'], p[key+'ceiling']
    if not isinstance(hi, (float, int)) or not isinstance(lo, (float, int)):
        return 'nonfinite'
    if lo <= a <= hi or close(lo,a) or close(hi,a):
        return 'range'
    return 'outside'


def audit():
    corpus = {r['play_id']: r for r in map(json.loads, (dest/'plays.jsonl').read_text().splitlines())}
    with open('docs/validation_d96.jsonl', 'w') as report:
        for session in (matrix, mixed):
            counts, unsupported = Counter(), Counter()
            observed = 0
            for r in joined(session):
                p, v, pid = score(r), r['verification'], r['play_id']
                diags = corpus.get(pid, {}).get('diagnostics', [])
                assert v['submission']=='match' and p['hand']==v['hand'], pid
                if v['scoring_cards']=='match':
                    assert p['scored']==r['prediction']['scored'], pid
                if v['joint']=='observed':
                    assert any(close(x,v['actual_score']) and close(y,v['actual_money'])
                               for x,y in p['wild_outcomes']), pid
                    observed += 1
                for dim in ('score','money'):
                    status = compare(p, v, dim)
                    level = p['confidence'][dim]
                    counts[(dim, level, status)] += 1
                    if level == 'deterministic' and status != 'point':
                        print(pid, dim, p['expected'], v['actual_'+dim], v[dim])
                    if v[dim] == 'match' and status != 'point':
                        assert pid == mixed+'-806' and dim=='score'
                        assert p['expected']==25904805902793 and v['actual_score']==1858140617
                        assert r['prediction']['expected']==v['actual_score']==p['expected']%2**32
                for d in diags:
                    dim = d['dimension']
                    assert p['hand']==d['actual_hand'] and p['scored']==d['actual_scored'], pid
                    assert p['legal']==d['actual_legal'], pid
                    if dim in ('score', 'money'):
                        status = compare(p, v, dim)
                        level = p['confidence'][dim]
                        key = 'money_' if dim == 'money' else ''
                        if d['file']=='unsupported':
                            unsupported[(dim,level,status)] += 1
                        result = dict(actual=v['actual_'+dim], expected=p[key+'expected'],
                                      floor=p[key+'floor'], ceiling=p[key+'ceiling'], confidence=level)
                    elif dim == 'joint':
                        assert all(compare(p,v,k)=='point' for k in ('score','money'))
                        status, result = 'pair_at_point', dict(score=p['expected'], money=p['money_expected'])
                    else:
                        status, result = 'ordered_match', dict(hand=p['hand'], scored=p['scored'])
                    changed = [c['id'] for c in p['scoring_entry'] if c.get('enh') !=
                               next(x for x in r['snapshot']['hand'] if x['id']==c['id']).get('enh')]
                    row = dict(play_id=pid, snapshot_id=r['snapshot_id'], dimension=dim, file=d['file'],
                               reason=d['reason'], before=r['prediction']['approximate'], after=p['approximate'],
                               converted=changed, comparison=status, **result)
                    if dim=='money' and status=='outside':
                        # A compatibility check on settled dollars only. This
                        # does not add hypothetical payouts to the estimate.
                        amounts = [e['event']['on_dissolve_dollars'] for e in p['transitions']
                                   if e['event']['action']=='dissolve_and_transfer']
                        assert amounts and len(set(amounts))==1
                        row['possible_dissolves'] = [n for n in range(1,len(amounts)+1)
                            if row['floor'] <= row['actual'] - n*amounts[0] <= row['ceiling']]
                        assert row['possible_dissolves']
                    print(json.dumps(row,separators=(',',':')),file=report)
            if session == mixed:
                assert observed == 42
            print(session, counts, unsupported)


if __name__ == '__main__':
    audit()
