"""Import the pinned Windows ZIP directly from Git and replay its bound plays."""
from collections import Counter, defaultdict
import json
from pathlib import Path
import re

from audit_stabilization import causes, close, compare, latencies, predict
from import_stabilization import Archive

SOURCE = '58808fac2ac081431ec30f375c22ec95f25549e2'
ZIP = 'debug/parity-validation-8c6d63e/parity-validation-8c6d63e.zip'
SHA = 'fc9f14893e300ec7b07a67a55a7a719c62c694ec4e218c28de57a45faf7ae168'
ENGINE = '8c6d63e43f8cd88e884b8ddff1e924edf0f26db3'
DLL = '7ea3ef0c4038526b42b527721336b48329e83ca550b2ca823f543db6a37be56a'
BUILD = dict(engine_commit=ENGINE, dll_sha256=DLL)
SUITES = {'stabilization': 3, 'focused': 10, 'regression-replay-v2': 53,
          'parity': 20, 'polychrome-probe-v2': 4}
OVER = 'case_1_duplicate_sort_ids_two_pair'


def replay(row):
    old, p = row['prediction'], predict(row)
    for key in ('confidence', 'legal', 'within_play_limit', 'hand', 'scored',
                'approximate', 'wild_model'):
        assert old[key] == p[key], (row['snapshot_id'], key)
    for key in ('expected', 'floor', 'ceiling', 'money_expected', 'money_floor', 'money_ceiling'):
        assert close(old[key], p[key]), (row['snapshot_id'], key)
    # Lua drops null enhancement fields on JSON round-trip.
    for view, saved in zip(p['scoring_entry'], old['scoring_entry'], strict=True):
        assert {k:v for k,v in view.items() if v is not None} == saved
    return p


def check_legacy(a, d):
    r, = a.rows(d, 'verify_legality')
    assert r['submission'] == 'mismatch' and r['legality'] == 'match' and r['actual_legal']
    assert r['play'] == r['actual_play'] and len(set(r['play'])) == len(r['play']) == 6
    assert r['snapshot']['reshuffled']['max_played_cards'] == 5
    p = replay(r)
    assert not p['within_play_limit'] and r['actual'] == p['expected'] == 308


def structured(a, d, n):
    marker = a.raw(d+'/complete').decode()
    assert marker.startswith(f'PASS\nCOMPLETE reason=complete cases={n} passed={n} failed=0 assertions_failed=0 ')
    log = a.raw(d+'/autoplay.log').decode()
    passed = re.findall(r'^PASS (\S+) ', log, re.M)
    assert len(passed) == len(set(passed)) == n
    selected, submitted, settled = {}, {}, set()
    for row in a.rows(d, 'bindings'):
        assert row['engine'] == BUILD
        case, phase = row['case'], row['phase']
        if phase == 'selected':
            assert case not in selected
            replay(row)
            selected[case] = row['play']
        elif phase == 'submitted':
            assert sorted(row['play']) == sorted(selected[case]) and case not in submitted
            submitted[case] = row
        elif phase == 'settled':
            assert case not in settled and row['play'] == submitted[case]['play']
            settled.add(case)
            yield submitted[case], row['verification'], []
        else:
            assert phase == 'recommendation'
    assert set(selected) == set(passed) and set(submitted) == settled
    assert settled == set(selected) - {'active_gold_sticker_is_approximate'}


def timings(a, d, summary, plays):
    polls = list(a.rows(d, 'timings'))
    ms = [p['ms'] for p in polls]
    search = summary['search']
    assert len(ms) == search['samples'] and close(sum(ms), search['total_ms'])
    assert max(ms) == search['peak_ms'] and len({p['id'] for p in polls}) == len(ms)
    assert summary['target']['slow_ms'] == 1000
    slow = {p['id']: p for p in polls if p['ms'] >= 1000}
    stages = Counter()
    for r in a.rows(d, 'slow'):
        assert slow.pop(r['id']).items() <= r.items() and r['request']
        stages[r['result']['stage']] += 1
    assert not slow
    peak = max(polls, key=lambda p: p['ms'])
    return dict(polls=latencies(ms), hands=latencies([r['search_ms'] for r in plays if 'search_ms' in r]),
                peak_poll=peak['id'], slow_stages=stages,
                optimality=Counter(p['optimality'] for p in plays),
                no_advice=sum('best_legal' not in p for p in plays))


def soak(a, d, plays):
    events = defaultdict(list)
    for e in a.rows(d, 'events'):
        if e.get('play_id'):
            events[e['play_id']].append(e)
    bound = zip(a.rows(d, 'bindings'), a.rows(d, 'submitted'), plays, strict=True)
    for i, (b, row, play) in enumerate(bound, 1):
        pid = d.split('/')[1] + '-' + str(i)
        assert play['index'] == b['hand']['index'] == i and play['play_id'] == row['play_id'] == pid
        assert play['snapshot_id'] == row['snapshot_id'] == pid+'/submitted'
        assert b['snapshot_id'] == pid+'/search' and b['selected'] == row['snapshot']
        assert b['hand']['play'] == row['play'] == play['play'] and play.get('best_legal') is not False
        trace = events.pop(pid)
        assert [e['card']['object'] for e in trace if e['event'] == 'schedule'
                and e['from'] == 'hand' and e['to'] == 'play'] == play['play']
        moves = [e['after'] for e in trace if e['event'] == 'emplace' and e['area'] == 'play']
        assert [m['object'] for m in moves] == play['play']
        for m, view in zip(moves, row['prediction']['scoring_entry'], strict=True):
            assert view['id'] == m['object'] and view.get('enh') == m.get('enh')
            assert view['debuff'] == bool(m.get('debuff'))
        v = play['verification']
        last, = [e for e in trace if e['event'] == 'last_score']
        assert last['format_probe'] == '0' and last['raw'] == v['raw_score']
        assert any(e['event'] == 'round_score' and e['raw'] == last['raw'] for e in trace)
        yield row, v, trace
    assert not events


def audit(a, d, pairs, inventory):
    logged = list(a.rows(d, 'unsupported'))
    diagnostics = {(r['play_id'], r['dimension']): r for r in logged}
    assert len(diagnostics) == len(logged)
    results, counts, totals = Counter(), Counter(), Counter(match=0, mismatch=0, approximate=0)
    for row, v, events in pairs:
        pid = row['play_id']
        assert pid == v['play_id'] and row['snapshot_id'] == v['snapshot_id']
        p = replay(row)
        legacy = row.get('case') == OVER
        assert p['within_play_limit'] == (not legacy)
        assert v['submission'] == ('mismatch' if legacy else 'match')
        if 'hidden_joker' not in p['approximate']:
            assert v['legality'] == v['hand_result'] == v['scoring_cards'] == 'match'
            assert p['legal'] == v['actual_legal'] and p['hand'] == v['hand'] and p['scored'] == v['actual_scored']
        assert float(v['raw_score']) == v['actual_score']
        counts['settled'] += 1
        if events:
            counts['entries'] += len(row['play'])
        if 'reshuffled_gold_sticker' in p['approximate']:
            counts['gold'] += 1
            counts['gold_with_copy'] += any(j.get('key') in ('j_blueprint', 'j_brainstorm')
                                            for j in row['snapshot']['jokers'])
        counts['large'] += v['actual_score'] > 2**31-1
        if v['joint'] == 'observed':
            assert any(close(x, v['actual_score']) and close(y, v['actual_money']) for x, y in p['wild_outcomes'])
            counts['joint'] += 1
        dissolves = []
        for e in events:
            if e['event'] == 'calculate_sticker' and e['key'] == 'gold':
                assert e['context']['other'] == e['card'] and e['values']['repetitions'] == 1
                counts['gold_returns'] += 1
            if e['event'] == 'start_dissolve' and e['card'].get('border') == 'brs_infected':
                dissolves.append(e['card']['object'])
        for dim in ('score', 'money', 'legality'):
            confidence = p['confidence'][dim]
            status = compare(p, v, dim)
            results[f'{dim}/{confidence}/{status}'] += 1
            if dim != 'legality':
                totals['match' if confidence == 'deterministic' else 'approximate'] += 1
            if confidence == 'deterministic':
                assert status == 'point' and v[dim] == 'match', (d, pid, dim)
            elif confidence == 'estimate':
                assert status in ('point', 'range') and v[dim] == 'probabilistic_observation'
            else:
                assert confidence == 'unsupported' and v[dim] in ('unsupported', 'hidden_information')
                diagnostic = diagnostics.pop((pid, dim), None)
                if diagnostic:
                    assert all(diagnostic[k] == row[k] for k in ('snapshot_id', 'play', 'snapshot', 'prediction'))
                    actual = diagnostic['actual' if dim == 'score' else 'actual_money']
                    assert actual == v['actual_'+dim]
                    counts['diagnostics'] += 1
                if dim == 'money' and status.startswith('outside/') and events and any(
                        e['event'] == 'context' for e in events):
                    sources = {t['source'] for t in p['transitions'] if t['event']['action']=='dissolve_and_transfer'
                               and t['event']['on_dissolve_dollars']==10}
                    assert set(dissolves) <= sources and len(dissolves) == int(status.split('/')[1].split()[0])
                    counts['outside_traced'] += 1
                assert causes(p, dim), (d, pid, dim)
                inventory.append(dict(session=d, play=pid, case=row.get('case'), dimension=dim,
                    result=status, actual=v['actual_legal' if dim == 'legality' else 'actual_'+dim], diagnostic=bool(diagnostic),
                    causes=causes(p, dim), tags=p['approximate'], infected_dissolves=dissolves))
    assert not diagnostics
    return dict(counts=counts, results=results, comparisons=totals)


def broken_evidence(a):
    broken, = a.rows('broken', 'bindings')
    assert not a.raw('broken/complete') and not a.raw('broken/observations.jsonl')
    assert broken['phase'] == 'selected' and broken['case'] == 'enter_bonus' and broken['engine'] == BUILD
    p = replay(broken)
    assert p['expected'] == 32 and p['hand'] == 'High Card' and broken['play'] == [839]
    assert len(broken['snapshot']['hand']) == 1
    events = list(a.rows('broken', 'events'))
    assert sum(e['event'] == 'emplace' and e['phase'] == 'waiting_hand' and e['area'] == 'hand'
               for e in events) == 8
    tail = [e for e in events if e['phase'] == 'setup_done']
    assert len(tail) == 7 and all(e['event']=='schedule' and e['from']=='deck' and e['to']=='hand' for e in tail)
    assert events[-7:] == tail
    # The earlier successful run has precisely the same seven scheduling calls.
    prior = Archive()
    selected, submitted, settled = [r for r in prior.rows('broken', 'bindings') if r['case'] == 'enter_bonus']
    assert len(selected['snapshot']['hand']) == 1 and len(submitted['snapshot']['hand']) == 8
    assert settled['verification']['actual_score'] == 32
    previous = [r for r in prior.rows('broken', 'events') if r.get('case') == 'enter_bonus'
                and r['phase'] == 'setup_done']
    assert previous[:7] == tail
    assert all(e['event'] == 'emplace' and e['area'] == 'hand' for e in previous[7:14])
    return dict(case=broken['case'], phase='selected', scheduled=len(tail), settled=0)


def main():
    if not __debug__:
        raise RuntimeError('Run without -O to enable validation')
    a = Archive(SOURCE, ZIP, ENGINE, DLL, SHA)
    report = dict(build=BUILD, source=SOURCE, sha256=SHA, sessions={})
    inventory = []
    for name in a.names:
        if '/verify' in name and name.endswith('.jsonl') and a.raw(name):
            assert name in ('overnight-replay/verify_legality.jsonl','regression-replay-v2/verify_legality.jsonl')
    for d in ('regression-replay-v2', 'overnight-replay'):
        check_legacy(a, d)
    log = a.raw('overnight-replay/autoplay.log').decode()
    assert a.raw('overnight-replay/complete') == b'1'
    assert len(re.findall(r'^result \S+ match=2 mismatch=0 approximate=0 ', log, re.M)) == 3
    assert log.strip().endswith('COMPLETE cases=3 match=6 mismatch=0 approximate=0')
    report['overnight'] = 3
    for d, n in SUITES.items():
        data = audit(a, d, structured(a, d, n), inventory)
        counts = data['comparisons']
        assert ' match={match} mismatch={mismatch} approximate={approximate} '.format(**counts) in a.raw(d+'/complete').decode()
        report['sessions'][d] = dict(cases=n, **data)
    report['broken'] = broken_evidence(a)
    totals = Counter()
    for d in a.sessions:
        s = json.loads(a.raw(d+'/summary.json'))
        assert s['mods']['balatro_reshuffled'] == '0.3.2' and s['diagnostics']['errors'] == 0
        assert a.raw(d+'/COMPLETE').decode().strip() == s['stop_reason'] in ('hands','matrix')
        plays = list(a.rows(d,'plays'))
        assert len(plays) == s['hands'] == s['target']['hands']
        if s['target']['matrix']:
            assert len({p['combo'] for p in plays}) == len(plays) == 96
        data = audit(a, d, soak(a, d, plays), inventory)
        assert data['comparisons'] == s['comparisons']
        if s['target']['matrix']:
            assert data['comparisons']['match'] == 192
        data.update(timing_ms=timings(a, d, s, plays), target=s['target'])
        report['sessions'][d] = data
        totals.update(data['comparisons'])
        totals.update(data['counts'])
        totals.update({k:s[k] for k in ('errors','stuck_recoveries','forced_restarts')})
    assert (totals['settled'], totals['match'], totals['approximate'], totals['mismatch']) == (1496,1847,1145,0)
    assert totals['outside_traced'] == 25 and totals['large'] == 55
    report['soaks'] = totals
    report['causes'] = Counter(r['dimension']+'/'+c for r in inventory for c in r['causes'])
    print(totals, len(inventory))
    Path('docs/coverage_8c6.json').write_text(json.dumps(report, sort_keys=True, indent=2)+'\n')
    with open('docs/unsupported_8c6.jsonl', 'w') as out:
        for row in inventory:
            print(json.dumps(row, separators=(',',':')), file=out)


if __name__ == '__main__':
    main()
