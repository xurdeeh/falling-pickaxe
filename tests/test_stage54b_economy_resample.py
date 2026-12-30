#!/usr/bin/env python3
"""24-seed *approximate* 5.4B economy bootstrap, not natural Godot play.

Input must be completed measured actual route JSON emitted by
`test_stage54b_full_route.gd` and identical frozen product revisions. Each draw
resamples one ENTIRE observed run row (joint depth, time, loot), conditioned on
permanent tool and world and nearest observed rank pair when exact unavailable.
No extrapolation to a missing tool/world or unknown cost. Distinct pseudo-
random draws over observed data are NOT independent physical layouts; repeated
samples, small rank pools, serial dependence and changed trajectories limit the
estimate. Treat as a calibration diagnostic, never evidence of 24 actual runs.
"""
from __future__ import annotations

import argparse
import collections
import hashlib
import json
from pathlib import Path
import random
import statistics
from typing import Any

ORDER = ("wood", "stone", "copper", "iron", "gold", "diamond", "netherite", "fire", "void")
BRANCHES = ("durability", "efficiency")
CAP = 6
WORLD_FOR = {wood: "ordinary" for wood in ORDER[:6]}
WORLD_FOR.update(netherite="fire", fire="fire", void="void")
GATES = {"fire": ("ordinary", "diamond", 96), "void": ("fire", "fire", 128)}
MIN_SECONDS = 8 * 3600
MAX_SECONDS = 12 * 3600


def ingest(paths: list[Path]):
    pool = collections.defaultdict(list)
    upgrade_costs: dict[tuple[str, str, int], dict[str, int]] = {}
    recipes: dict[str, dict[str, int]] = {}
    completed, excluded, manifests = [], [], set()
    observed_profiles = []
    source_fingerprints = []
    for path in paths:
        raw = path.read_bytes()
        doc = json.loads(raw)
        if doc.get("kind") != "actual-natural-physics":
            raise ValueError(f"not a natural physics report: {path}")
        manifest_path = path.with_name("source-hashes.txt")
        if not manifest_path.is_file():
            raise ValueError(f"frozen source-hashes.txt absent for {path}; cannot verify compatibility")
        product_lines = [x for x in manifest_path.read_text().splitlines() if "  scripts/" in x]
        if not product_lines:
            raise ValueError(f"product source hashes absent: {manifest_path}")
        manifest = hashlib.sha256("\n".join(sorted(product_lines)).encode()).hexdigest()
        manifests.add(manifest)
        source_fingerprints.append({"path": str(path), "json_sha256": hashlib.sha256(raw).hexdigest(), "product_manifest_sha256": manifest})
        for report in doc.get("reports", []):
            if not report.get("complete"):
                excluded.append({"seed":report.get("seed"),"reason":"incomplete measured acquisition"})
                continue
            # Time-target miss alone does not invalidate real physics samples;
            # other failed integrity tests can invalidate a resampling input.
            failures = [x for x in report.get("failures", []) if not x.startswith("approved full route target")]
            if failures:
                excluded.append({"seed":report.get("seed"),"reason":"integrity/physical failures", "failures":failures})
                continue
            if len(report.get("stages", [])) != 8:
                raise ValueError(f"not eight measured tier transitions: {path}")
            completed.append(report["seed"])
            observed_profiles.append({"seed":report["seed"], "attempts":report["attempts"], "seconds":report["seconds"],"target_met":report.get("target_met",False)})
            for row in report["samples"]:
                if row["tool"] not in ORDER or row["world"] not in ("ordinary","fire","void") or row["seconds"] <= 0 or row["depth"] <= 0:
                    raise ValueError("bad measured sample")
                pool[row["tool"],row["world"]].append(row)
            for action in report["actions"]:
                costs = {key:int(value) for key,value in action["cost"].items()}
                if not costs or any(v <= 0 for v in costs.values()):
                    raise ValueError("nonpositive costs in actual purchase log")
                if action["type"] == "upgrade":
                    index = (action["tool"], action["branch"], int(action["rank"]))
                    old = upgrade_costs.setdefault(index, costs)
                elif action["type"] == "craft":
                    index = action["tool"]
                    old = recipes.setdefault(index, costs)
                else:
                    raise ValueError("unknown measured purchase action")
                if old != costs:
                    raise ValueError(f"incompatible prices in inputs: {index}")
    if len(manifests)!=1:
        raise ValueError("product source differs between inputs; do not combine versions")
    if not completed:
        raise ValueError(f"no complete integrity-valid measured route; excluded={excluded}")
    if len(set(completed)) != len(completed):
        raise ValueError("duplicate seed across measured reports")
    if len(upgrade_costs) != 8*2*CAP or set(recipes) != set(ORDER[1:]):
        raise ValueError("not all 96 rank costs and eight recipes were measured")
    return pool, upgrade_costs, recipes, source_fingerprints, observed_profiles, excluded


def quantiles(numbers):
    v = sorted(numbers)
    if not v:
        return None
    if len(v)==1:
        return {"min":v[0],"p10":v[0],"median":v[0],"p90":v[0],"max":v[0]}
    q = statistics.quantiles(v,n=10,method="inclusive")
    return {"min":v[0],"p10":q[0],"median":statistics.median(v),"p90":q[-1],"max":v[-1]}


def simulate(number, pools, upgrade_costs, recipes, order, max_attempts, max_active_seconds):
    rng = random.Random(f"54b-bootstrap-{number}")
    inventory: collections.Counter[str] = collections.Counter()
    unlocked = {"ordinary"}
    ranks = {tool: {kind:0 for kind in BRANCHES} for tool in ORDER}
    seen_permanent = {"wood"}
    attempts = 0
    elapsed = 0.0
    rank_fallback = 0
    singleton_draws = 0
    stage_rows: list[dict[str,Any]] = []
    failure = None

    def afford(cost):
        return all(inventory[k]>=v for k,v in cost.items())

    def debit(cost):
        if not afford(cost):
            raise ValueError("approximate simulated resource overdraft")
        inventory.subtract(cost)

    def next_costs(tool, target, recipe_in_world):
        combined = collections.Counter()
        for branch in BRANCHES:
            if ranks[tool][branch]<CAP:
                combined.update(upgrade_costs[tool,branch,ranks[tool][branch]+1])
        if recipe_in_world:
            combined.update(recipes[target])
        return {k:v-inventory[k] for k,v in combined.items() if v>inventory[k]}

    def sample_run(tool, world, needs, target_gate=None):
        nonlocal attempts, elapsed, rank_fallback, singleton_draws, failure
        if attempts>=max_attempts or elapsed>=max_active_seconds:
            failure="watchdog: no completion within capped attempts/time"
            return None
        if world not in unlocked or tool not in seen_permanent:
            failure="approximate run requested unavailable tool/world"
            return None
        rows = pools.get((tool,world),[])
        if not rows:
            failure=f"missing empirical tool/world sample pool {tool}/{world}"
            return None
        distance = lambda r: abs(r["durability_rank"]-ranks[tool]["durability"])+abs(r["efficiency_rank"]-ranks[tool]["efficiency"])
        best_distance = min(map(distance,rows))
        near = [r for r in rows if distance(r)==best_distance]
        if best_distance:
            rank_fallback += 1
        if len(near)==1:
            singleton_draws += 1
        selected = rng.choice(near)
        attempts += 1
        elapsed += selected["seconds"]
        useful = sum(min(n, needs.get(k,0)) for k,n in selected["loot"].items())
        inventory.update({k:int(n) for k,n in selected["loot"].items()})
        gate_opened = False
        for target, (from_world, required_tool, min_depth) in GATES.items():
            if target not in unlocked and world==from_world and tool==required_tool and selected["depth"]>=min_depth:
                unlocked.add(target)
                gate_opened = gate_opened or (target==target_gate)
        return useful>0 or gate_opened

    def buy_ranks(tool):
        while True:
            if order=="durability_first":
                chosen=BRANCHES
            elif order=="efficiency_first":
                chosen=tuple(reversed(BRANCHES))
            elif ranks[tool]["efficiency"]<=ranks[tool]["durability"]:
                chosen=tuple(reversed(BRANCHES))
            else:
                chosen=BRANCHES
            did=False
            for branch in chosen:
                rank=ranks[tool][branch]
                if rank>=CAP:
                    continue
                cost=upgrade_costs[tool,branch,rank+1]
                if afford(cost):
                    debit(cost)
                    ranks[tool][branch]+=1
                    did=True
                    break
            if not did:
                return

    for tool,target in zip(ORDER,ORDER[1:]):
        from_world=WORLD_FOR[tool]
        to_world=WORLD_FOR[target]
        start_runs=attempts
        start_seconds=elapsed
        streak=longest=useful_runs=0

        def run_for(world, needs, gate_goal=None):
            nonlocal streak,longest,useful_runs
            result=sample_run(tool,world,needs,gate_goal)
            if result is None:
                return False
            if result:
                useful_runs+=1
                streak=0
            else:
                streak+=1
                longest=max(longest,streak)
            return True

        while min(ranks[tool].values())<CAP:
            buy_ranks(tool)
            if min(ranks[tool].values())>=CAP:
                break
            if not run_for(from_world,next_costs(tool,target,from_world==to_world)):
                break
        if failure is None and to_world!=from_world:
            while to_world not in unlocked:
                if not run_for(from_world,{},to_world):
                    break
        if failure is None:
            while not afford(recipes[target]):
                if not run_for(to_world,next_costs(tool,target,True)):
                    break
        if failure is not None:
            break
        if min(ranks[tool].values())!=CAP:
            failure=f"rank gate blocked {target}"
            break
        debit(recipes[target])
        seen_permanent.add(target)
        stage_rows.append({"tool":target,"seconds":elapsed-start_seconds,"attempts":attempts-start_runs,"useful_attempts":useful_runs,"max_no_useful_streak":longest,"cumulative_seconds":elapsed,"cumulative_attempts":attempts})
    return {"draw_seed":number,"complete":failure is None and "void" in seen_permanent,"target_met":failure is None and MIN_SECONDS<=elapsed<=MAX_SECONDS,"seconds":elapsed,"attempts":attempts,"rank_fallback_draws":rank_fallback,"singleton_draws":singleton_draws,"stages":stage_rows,"failure":failure}


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--input",type=Path,action="append",required=True)
    parser.add_argument("--output",type=Path,required=True)
    parser.add_argument("--draws",type=int,default=24)
    parser.add_argument("--order",choices=["balanced","efficiency_first","durability_first"],default="balanced")
    parser.add_argument("--max-attempts",type=int,default=600)
    parser.add_argument("--max-active-seconds",type=int,default=16*3600)
    args=parser.parse_args()
    if min(args.draws,args.max_attempts,args.max_active_seconds)<=0:
        parser.error("draw/attempt/time limits must be positive")
    pools,upgrade_costs,recipes,sources,actual,excluded=ingest(args.input)
    rows=[simulate(i,pools,upgrade_costs,recipes,args.order,args.max_attempts,args.max_active_seconds) for i in range(args.draws)]
    completed=[r for r in rows if r["complete"]]
    total_draws=sum(r["attempts"] for r in rows)
    result={"kind":"approximate-empirical-bootstrap-not-physical-layouts","physical_source_profiles":actual,"source_files":sources,"excluded_profiles":excluded,"draws":args.draws,"order":args.order,"completed":len(completed),"target_met":sum(r["target_met"] for r in rows),"attempt_quantiles_completed":quantiles([r["attempts"] for r in completed]),"active_seconds_quantiles_completed":quantiles([r["seconds"] for r in completed]),"rank_fallback_fraction":sum(r["rank_fallback_draws"] for r in rows)/max(1,total_draws),"singleton_draw_fraction":sum(r["singleton_draws"] for r in rows)/max(1,total_draws),"empirical_pool_sizes":{f"{tool}/{world}":len(rows) for (tool,world),rows in pools.items()},"failure_counts":collections.Counter(r["failure"] for r in rows if r["failure"]),"rows":rows}
    args.output.write_text(json.dumps(result,indent=2,ensure_ascii=False))
    print(json.dumps({k:v for k,v in result.items() if k not in ["rows","source_files"]},indent=2,ensure_ascii=False))


if __name__=="__main__":
    main()
