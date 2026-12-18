"""Import the exact evidence from the archived soak, grouping duplicate observations."""
import json
import subprocess
from pathlib import Path

revision = "833dfc905c18617890e53df0828532b808257aaa"
plays = {}
for name in ["verify", "verify_approximate", "verify_hand"]:
    source = f"{revision}:debug/soak-test/{name}.jsonl"
    data = subprocess.check_output(["git", "show", source]).decode()
    for i, line in enumerate(data.splitlines(), 1):
        record = json.loads(line)
        snap = record["snapshot"]
        assert snap["reshuffled"]["runtime"]["version"] == "0.3.2"
        assert all(set(card) <= {"id", "hidden"} for card in snap["hand"] if card.get("hidden"))
        key = (json.dumps(snap, sort_keys=True), tuple(record["play"]))
        common = {k: record.pop(k) for k in ("snapshot", "play", "prediction", "actual_hand", "actual_scored")}
        play = plays.setdefault(key, dict(common, observations=[]))
        assert all(play[k] == v for k, v in common.items())
        if any(c.get("hidden") for c in snap["hand"]):
            cause = "hidden_information"
        elif common["prediction"]["hand"] != common["actual_hand"]:
            cause = "hand_detection_and_scoring_cards"
        elif name == "verify" and i == 21:
            cause = "deterministic_blackboard"
        else:
            cause = "wild_cash_timing"
        play["observations"].append(dict(record, source=f"{name}:{i}", cause=cause,
            dimension="money" if "actual_money" in record else "score"))
assert len(plays) == 44
with Path("engine/tests/soak_032.jsonl").open("w") as out:
    for play in plays.values():
        print(json.dumps(play, separators=(",", ":")), file=out)
