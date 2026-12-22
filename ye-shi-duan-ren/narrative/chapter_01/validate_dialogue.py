"""Static chapter graph integrity validator; run from any directory."""
from pathlib import Path
import json
from collections import Counter

root = Path(__file__).resolve().parent
manifest = json.loads((root / "manifest.json").read_text(encoding="utf-8"))
nodes = {}
for path in sorted((root / "dialogue").glob("*.json")):
    data = json.loads(path.read_text(encoding="utf-8"))
    assert data["schema_version"] == 1
    for node in data["nodes"]:
        assert node["id"] not in nodes, node["id"]
        assert node["lines"] and node["choices"], node["id"]
        nodes[node["id"]] = node
encounters = {e["id"]: e for e in manifest["encounters"]}
choice_ids = set()
valid_cond = {"has","lacks","any","money","result","can"}
valid_effect = {"flag","clear","reward","consume","money","rel","action","encounter"}
valid_check = {"observe","street","tech","empathy"}
flags_produced = set(manifest["initial_state"]["flags"]) | set(manifest["external_flags"])
flags_produced |= {e["once_flag"] for e in manifest["entry_rules"] if e["once_flag"]}
flags_used = set()
for n in nodes.values():
    for line in n["lines"]:
        assert line["speaker"] and line["text"]
    for c in n["choices"]:
        assert c["id"] not in choice_ids and c["text"]
        choice_ids.add(c["id"])
        assert c["to"] == "END" or c["to"] in nodes, c
        assert c["transition"] in {"local","walk_if_different_zone","encounter","rescue"}
        if "check" in c:
            ck=c["check"]
            assert ck["skill"] in valid_check and isinstance(ck["dc"],int) and ck["fail"] in nodes, c
        for cond in c["conditions"]:
            kind, value, *rest = cond.split(":")
            assert kind in valid_cond and value, cond
            if kind in {"has","lacks","any"}:
                flags_used.update(value.split(","))
            if kind == "money": assert int(value)>=0
            if kind == "result": assert value in encounters and rest[0] in {"win","loss","retreat"}
        for eff in c["effects"]:
            kind, value, *rest = eff.split(":")
            assert kind in valid_effect and value, eff
            if kind in {"flag","reward"}: flags_produced.add(value)
            if kind == "money": int(value)
            if kind == "rel": int(rest[0])
            if kind == "encounter":
                assert value in encounters and c["to"] == encounters[value]["result_node"], c
                assert c["transition"] == "encounter"
for e in manifest["entry_rules"]:
    assert e["node"] in nodes, e
    for cond in e["conditions"]:
        kind, value, *rest=cond.split(":")
        assert kind in valid_cond
        if kind in {"has","lacks","any"}: flags_used.update(value.split(","))
assert not flags_used - flags_produced, flags_used-flags_produced
seen=set()
todo=[e["node"] for e in manifest["entry_rules"]]
while todo:
    k=todo.pop()
    if k=="END" or k in seen: continue
    seen.add(k)
    for c in nodes[k]["choices"]:
        todo.append(c["to"])
        if "check" in c: todo.append(c["check"]["fail"])
assert seen == set(nodes), set(nodes)-seen
endings=[n for n in nodes.values() if n["kind"]=="epilogue"]
for n in endings:
    inbound=[c for source in nodes.values() for c in source["choices"] if c["to"]==n["id"]]
    assert inbound and all("lacks:resolution" in c["conditions"] and "flag:resolution" in c["effects"] for c in inbound), n["id"]
for e in encounters.values():
    assert e["result_node"] in nodes
    if e["type"]!="训练":
        outcomes={k.split(":")[-1] for c in nodes[e["result_node"]]["choices"] for k in c["conditions"] if k.startswith("result:"+e["id"]+":")}
        assert outcomes=={"win","retreat","loss"},e
print(f"PASS: {len(nodes)} unique nodes, {len(choice_ids)} unique choices, {len(seen)} reachable, {len(encounters)} encounters, {len(endings)} mutually exclusive epilogues.")
print("Static validation only. Real input, combat outcomes, economic transactions and save persistence must be tested in engine.")
