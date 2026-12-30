"""Reconcile native run reports from zero stock, using production data and an independent integer ledger."""
import argparse
import collections
import hashlib
import json
from pathlib import Path

class LedgerError(ValueError):
    pass

def need(ok, what):
    if not ok:
        raise LedgerError(what)

def gd_const(src, name):
    marker = f"const {name}:Dictionary="
    i = src.index(marker) + len(marker)
    return json.JSONDecoder().raw_decode(src, i)[0]

def replay(root, path, optional=None, partial_ok=False):
    raw = json.loads(path.read_bytes())
    finished = bool(raw['complete'])
    target_prefix='approved full route target 8–12 active simulated hours, actual='
    need(raw['kind']=='actual-natural-physics' and not [f for f in raw['failures'] if not f.startswith(target_prefix)], 'source must be natural with no failed mechanical checks')
    need(finished or partial_ok, 'unfinished route')
    route = raw['reports'][0] if finished else raw['current']
    need(not finished or len(raw['reports'])==1, 'one source route required')
    source = (root/'scripts/progression_defs.gd').read_text('utf-8')
    tools, upgrades, worlds, names = [gd_const(source,k) for k in ('TOOLS','UPGRADES','WORLDS','NAMES')]
    ladder = list(tools)
    need(ladder==['wood','stone','copper','iron','gold','diamond','netherite','fire','void'], 'strict mandatory nine-tool path')
    ids = set(names)-{'tnt'}
    need(len(ids)==42, 'exact 42 IDs')
    inv = collections.Counter()
    spent = collections.Counter()
    harvested = collections.Counter()
    ranks = {k:{'efficiency':0,'durability':0} for k in ladder}
    owns={'wood'}
    opened={'ordinary'}
    use_streak = collections.defaultdict(int)
    no_use = collections.defaultdict(int)
    useful = collections.Counter()
    world_runs=collections.Counter()
    collected_counts=collections.Counter()
    ordered_seeds=set(); sec=0.; ticks=0; rowcount=0
    special=collections.Counter()
    last_depths=collections.Counter()
    previous_depths=collections.Counter()
    before = route['initial_inventory']
    need(set(before)==set(names) and not any(before.values()), 'not an empty profile')
    def debit(a):
        tool=a['tool']
        if a['type']=='upgrade':
            branch=a['branch']
            need(tool in owns and branch in ('durability','efficiency') and a['rank']==ranks[tool][branch]+1<=6,'forbidden rank or tool')
            price=upgrades[tool][branch][ranks[tool][branch]]
            ranks[tool][branch]+=1
        else:
            need(a['type']=='craft' and tool not in owns, 'double craft or invalid operation')
            pred=tools[tool]['requires']
            need(pred in owns and all(v==6 for v in ranks[pred].values()), 'crafted with a nonmaxed predecessor')
            need(tools[tool]['world'] in opened, 'crafted with closed world')
            price=tools[tool]['recipe'];owns.add(tool)
        need(price and a['cost']==price, 'price drift from authoritative data')
        for k,v in price.items():
            need(k in ids and type(v)==int and v>0 and inv[k]>=v, f'insufficient actual {k}: {inv[k]} for {a}')
            inv[k]-=v;spent[k]+=v
    def add_sample(s, *, classified=False, addon=False, local_t=0, i=0):
        nonlocal ticks,sec,rowcount
        tool,world=s['tool'],s['world']
        need(tool in owns and world in opened and s['permanent_tool']==tool and s['durability_rank']==ranks[tool]['durability'] and s['efficiency_rank']==ranks[tool]['efficiency'],'unowned loadout')
        need(isinstance(s['ticks'],int) and s['ticks']>0 and abs(s['seconds']-s['ticks']/60)<1e-7 and s['depth']>0 and s['peak_chunks']<=8,'invalid depth, duration or stream size')
        need(s['layout_seed'] not in ordered_seeds and len(s['layout_seed'])==64,'duplicate or malformed physical seed')
        ordered_seeds.add(s['layout_seed'])
        expected_open=[]
        for key in ('fire','void'):
            w=worlds[key]
            if key not in opened and tool==w['requires_tool'] and world==w['requires_world'] and s['depth']>=w['depth_required']:
                expected_open.append(key)
        need(sorted(s['opened'])==sorted(expected_open),'gate not triggered by exact tool/world/depth')
        if classified:
            successor=ladder[ladder.index(tool)+1]
            req=collections.Counter()
            if not s['gate_goal']:
                for b in ranks[tool]:
                    if ranks[tool][b]<6:req.update(upgrades[tool][b][ranks[tool][b]])
                if world==tools[successor]['world']:req.update(tools[successor]['recipe'])
            deficit={k:qty-inv[k] for k,qty in req.items() if qty>inv[k]}
            need(deficit==s['deficits_before'],'independent target shortages diverged')
            benefit=sum(min(qty,s['loot'].get(k,0)) for k,qty in deficit.items())
            source_gate=next((k for k in ['fire','void'] if worlds[k]['requires_world']==world and worlds[k]['requires_tool']==tool),'')
            made_gate_progress=bool(s['gate_goal']) and (s['gate_goal'] in expected_open or (source_gate and s['depth']>previous_depths[world]))
            need(benefit==s['useful_loot'] and bool(made_gate_progress)==s['gate_progress'],'different useful-run tally')
            if benefit or made_gate_progress: useful[tool]+=1;use_streak[tool]=0
            else:
                use_streak[tool]+=1;no_use[tool]=max(no_use[tool],use_streak[tool])
        opened.update(expected_open)
        for k in ('fire','void'):
            w=worlds[k]
            if w['requires_tool']==tool and w['requires_world']==world:previous_depths[world]=max(previous_depths[world],s['depth'])
        last_depths[world]=max(last_depths[world],s['depth'])
        for k,num in s['loot'].items():
            need(k in ids and type(num)==int and num>0,'noncollectible or invalid award')
            inv[k]+=num;harvested[k]+=num
        need(all(type(s[k])==int and 0<=s[k]<=3 for k in ('benches','anvils')) and s['tnt']>=0,'unbounded/or invented buff')
        for k in ('anvils','benches','tnt'):special[k]+=s[k]
        world_runs[world]+=1;rowcount+=1;ticks+=s['ticks'];sec=ticks/60.
        if classified:
            need(s['attempt']==rowcount and abs(s['cumulative_seconds']-sec)<1e-5,'wrong attempt count/time')
    def actions_at(actions):
        result=collections.defaultdict(list)
        for a in actions:result[a['at_attempt']].append(a)
        return result
    groups=actions_at(route['actions'])
    for a in groups.pop(0,[]):debit(a)
    for s in route['samples']:
        add_sample(s,classified=True)
        for a in groups.pop(rowcount,[]):
            need(abs(a['at_seconds']-sec)<1e-5,'wrong action timestamp')
            debit(a)
    need(not groups,'nonexistent purchase attempt')
    for s in route['stages']:
        need(useful[s['from']]==s['useful_attempts'] and no_use[s['from']]==s['max_no_useful_streak'],'stage usefulness differs')
    def reconcile(state):
        need(set(state['resources'])==set(names) and all(inv[k]==v for k,v in state['resources'].items()),'inventory not explained by harvested minus actual spending')
        need(state['last_run_id']==rowcount and state['attempt_serial']==rowcount,'counted unexplained run or abort')
        need({w for w,flag in state['worlds'].items() if flag}==opened and all(world_runs[k]==v for k,v in state['completed_runs'].items()) and all(last_depths[k]==v for k,v in state['best_depth'].items()),'world progression not reproduced')
        for k,t in state['tools'].items():
            need(t['owned']==(k in owns) and all(t[b+'_rank']==ranks[k][b] for b in ranks[k]),'wrong stored tool or rank')
    main=dict(status='complete' if finished else 'partial',attempts=rowcount,active_seconds=sec,hours=sec/3600.,loot_blocks=sum(harvested.values()),unique_seeds=len(ordered_seeds),ranks=sum(sum(t.values()) for t in ranks.values()),used_resource_ids=len(spent),earned_ids=len(harvested),permanent_picks=len(owns),useful_by_tier=dict(useful),max_unproductive_streak=dict(no_use),run_buffs=dict(special),active_target_hours=[8,12])
    if finished:
        need(route['complete'] and len(owns)==9 and main['ranks']==96,'incomplete mandatory finish')
        main['target_met']=(8*3600<=sec<=12*3600)
        need(route['target_met']==main['target_met'],'target flag does not match the recorded duration')
        reconcile(route['final_profile'])
        add_sample(route['final_void_smoke'])
        reconcile(route['after_smoke_profile'])
    if optional:
        need(finished,'postgame requires finished source')
        extra=json.loads(optional.read_bytes());need(extra['complete'] and not extra['failures'],'optional route did not finish')
        ex=extra['reports'][0]
        reconcile(ex['after_smoke_profile'])
        groups=actions_at(ex['actions'])
        for a in groups.pop(0,[]):debit(a)
        for n,s in enumerate(ex['samples'],1):
            add_sample(s,addon=True)
            for a in groups.pop(n,[]):debit(a)
        need(not groups,'optional orphan purchases')
        reconcile(ex['final_profile'])
        need(len(spent)==42 and all(v==6 for t in ranks.values() for v in t.values()),'not all resources actually spent in full + optional progression')
        main['including_optional_void']=dict(all_attempts=rowcount,including_regular_void_smoke=True,all_active_seconds=sec,optional_attempts=ex['attempts'],optional_seconds=ex['seconds'],all_ranks=108,all_collected_ids=len(harvested),all_spent_ids=len(spent),quantities_actually_spent=dict(spent),quantities_physically_harvested=dict(harvested))
    return {'source_route_sha256':hashlib.sha256(path.read_bytes()).hexdigest(),'validation':'Independent Python replay against original purchase tables; physics contact/journal inputs are checked by the separate native Godot run, not recreated in this ledger.',**main}

if __name__=='__main__':
    ap=argparse.ArgumentParser()
    ap.add_argument('raw',type=Path);ap.add_argument('--root',type=Path,default=Path(__file__).resolve().parents[1]);ap.add_argument('--optional',type=Path);ap.add_argument('--allow-partial',action='store_true');ap.add_argument('--out',type=Path)
    args=ap.parse_args();result=replay(args.root,args.raw,args.optional,args.allow_partial);out=json.dumps(result,ensure_ascii=False,indent=2,sort_keys=True)
    if args.out:args.out.write_text(out+'\n',encoding='utf-8')
    print(out)
