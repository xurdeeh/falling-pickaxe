"""Mutation checks: these deliberately broken copies are never fed to the game."""
import copy,json,tempfile,sys
from pathlib import Path
from stage7_replay_natural_ledger import replay,LedgerError
p=Path(sys.argv[1]);raw=json.loads(p.read_bytes());root=Path(__file__).resolve().parents[1]
cases={}
def challenge(name,mutate):
    x=copy.deepcopy(raw);r=x['reports'][0] if x['complete'] else x['current']
    mutate(r)
    with tempfile.TemporaryDirectory() as d:
        target=Path(d)/'deliberately-invalid.json';target.write_text(json.dumps(x))
        try: replay(root,target,partial_ok=True)
        except LedgerError as ex: cases[name]=str(ex);return
    raise AssertionError(f'corrupt case not detected: {name}')
def change(d,**kv):d.update(kv)
challenge('duplicate physical seed',lambda r:change(r['samples'][1],layout_seed=r['samples'][0]['layout_seed']))
challenge('special TNT reported as ordinary loot',lambda r:change(r['samples'][0]['loot'],tnt=1))
challenge('free purchase',lambda r:change(r['actions'][0],cost={}))
challenge('rank bypass',lambda r:change(r['actions'][0],rank=6))
challenge('unearned equipped pick',lambda r:change(r['samples'][0],tool='void',permanent_tool='void'))
challenge('fraudulent world gate',lambda r:change(r['samples'][0],opened=['void']))
challenge('fabricated useful run',lambda r:change(r['samples'][0],useful_loot=r['samples'][0]['useful_loot']+1))
challenge('duration doubled',lambda r:change(r['samples'][0],seconds=r['samples'][0]['seconds']*2))
if raw['complete']:
    challenge('final stock gains without mining',lambda r:change(r['final_profile']['resources'],grass=r['final_profile']['resources']['grass']+1))
print(json.dumps({'rejected_corrupt_diagnostic_copies':len(cases),'cases':cases},indent=2))
