"""Verify the historical Stage 5 baseline plus reviewed runtime changes through 0.5.27."""
from pathlib import Path
import hashlib,json
p=Path(__file__).resolve().parents[1]
sha=lambda f:hashlib.sha256(f.read_bytes()).hexdigest()
load=lambda f:json.loads(f.read_text())
expected={}
for f,h in load(p/'tests/approved_natural_assets.json').items():expected['assets/'+f]=h
assert len(expected)==40
for directory,filename in [('stage5-world','World-art-expanded-manifest.json'),('stage5-world-parity','Bedrock-reference-manifest.json')]:
 source=p/'assets/source'/directory;m=load(source/filename)
 for file,d in m['files'].items():
  if file.startswith('assets/'):
   assert file not in expected, file;expected[file]=d['sha256']
  else:assert sha(source/file)==d['sha256'], file
source=p/'assets/source/stage5-art';m=load(source/'pickaxe-tier-manifest.json')
assert m['canonical_diamond']['sha256']==expected['assets/pickaxe.png']
assert len(m['selected_derivatives'])==9
for d in m['selected_derivatives']:
 f=d['runtime_path'];assert f not in expected;expected[f]=d['sha256']
expected[m['workshop_background']['asset']]=m['workshop_background']['sha256']
for f,h in m['source_files'].items():assert sha(source/f)==h,f
# Baseline scope remains exact; allow only the three explicitly selected
# review assets, anchored independently of the mutable provenance JSON.
assert len(expected)==79
workshop_manifest=p/'docs/workshop_material_palettes.json'
assert sha(workshop_manifest)=='d521baedac6ae739f567f100e5c1ccfe6370eb8dd34445281ee616d7c7d4e773'
workshop_data=load(workshop_manifest)
extra={
 'assets/workshop_scenes/iron.png':'cb3e9b34b0000bbeb48ca98114b9fa3d9d38f323a75f1c2e0be2a1913e399841',
 'assets/workshop_scenes/workshop_material_mask.png':'396a39a142caf73bbb5fedb40bd41178f20bcf579ca0f728bcb2ab92381a81a2',
 'assets/workshop_scenes/workshop_special_mask.png':'8dc345bc1392a4bc563d307f121015f6a3b12debbf3abd7c27878a0a3c4b7e69'
}
assert list(extra.values())==[workshop_data['base_scene_sha256'],workshop_data['material_mask_sha256'],workshop_data['special_mask_sha256']]
assert not set(extra).intersection(expected)
expected.update(extra)
assert len(expected)==82
# Final R22 plus approved R26 header-free UI-only allowlist anchored to verified archive chain.
ui_manifest=p/'tests/approved_r22_ui_assets.json'
assert sha(ui_manifest)=='634e115277d39ba2bdef83b9bccfe94cfe66adb7077677a8549b9f57120325c3'
ui_data=load(ui_manifest)
ui_extra=ui_data['png_sha256']
assert len(ui_extra)==136 and not set(ui_extra).intersection(expected)
expected.update(ui_extra)
assert len(expected)==218
# Approved HD replacement-only overlay. The original source manifests above
# remain immutable and still prove the prior attribution and exact old scope.
hd_manifest=p/'tests/approved_hd_056_assets.json'
assert sha(hd_manifest)=='c644acab566db5b574b58c252fbb8d9c3c04c18dd908d6b6849d489f880536c9'
hd=load(hd_manifest)
assert hd['base_sha256']=='6dd60162cb8f2a639237046851fdbe95071660d757d3f232fff4e94417202165'
assert len(hd['files'])==180 and set(hd['files'])<=set(expected)
for path,d in hd['files'].items():
 assert expected[path]==d['prior_sha256'],path
 # PNG IHDR is a canonical, dependency-free dimension gate.
 import struct
 raw=(p/path).read_bytes()
 assert raw[:8]==b'\x89PNG\r\n\x1a\n' and list(struct.unpack('>II',raw[16:24]))==d['size'],path
 expected[path]=d['sha256']
for path,h in hd['source_files'].items():assert sha(p/path)==h,path
# Provenance consistency: all 43 display material glyphs and two recipe
# variants use the exact approved B source faces; all 10 UI pickaxe glyphs
# are derived from the exact selected tool runtime textures.
hd_source=p/'assets/source/hd_056'
materials=load(hd_source/'resources/docs/r29-hd-resource-glyphs-manifest.json')['files']
assert len(materials)==45 and len({v['id'] for v in materials.values()})==43
for path,d in materials.items():
 assert expected[path]==d['sha256']
 assert expected['assets/'+d['front_source_filename']]==d['front_source_sha256']
 assert d['front_size']==[128,128]
tools=load(hd_source/'tools/docs/r29-hd-tool-glyphs-manifest.json')['files']
assert len(tools)==10
for path,d in tools.items():
 assert expected[path]==d['sha256']
 assert expected[d['source_runtime_path']]==d['source_runtime_sha256']
 assert d['source_rgba_crop_exact'] and d['source_gameplay_alpha_equal_prior'] and d['source_crop']==[10,10,118,118]
# Stage5.1 adds exactly the ten separately approved original masks; old
# 218 runtime PNG bytes and source/derivative notices remain anchored above.
crack_manifest=p/'assets/source/cracks_057/manifest.json'
assert sha(crack_manifest)=='fd72fd53ea98e8b36bdb9785e761e1f670fb25b7e006e5fd3780aa6bbd517ffa'
assert sha(p/'assets/source/cracks_057/render_10_step_crack_design.py')=='137fe7c9dd0bf52f48de576d95615373afd1a0aeafb45bcc23decf271ce3007d'
cracks=load(crack_manifest)
assert cracks['canonical_zip_sha256']=='a0fb355f842e7ffbbc99751f1a7b7cc48434e8e443d2160ee72bc6e9b7624840'
assert len(cracks['stages'])==10
for i,row in enumerate(cracks['stages'],1):
 assert row['stage']==i and row['dimensions']==[128,128]
 path=f'assets/cracks/crack_stage_{i:02}.png'
 assert path not in expected
 raw=(p/path).read_bytes()
 assert raw[:8]==b'\x89PNG\r\n\x1a\n' and list(struct.unpack('>II',raw[16:24]))==[128,128] and raw[25]==6
 expected[path]=row['sha256']
 imp=(p/(path+'.import')).read_text()
 assert 'compress/mode=0' in imp and 'mipmaps/generate=false' in imp and 'process/size_limit=0' in imp
assert len(expected)==228
buffs=load(p/'assets/source/buffs_058/manifest.json')
assert buffs['approved_pack_sha256']=='61a10e3399cc5e83ab8ab90027e5a140863c6bf773dfd3bedde0902edf9a9c17'
selected={'anvil':'2f4160d4f11b60b641a139e67513e07faeb4f84c74c8b0d6653fbee66acac4c5','workbench':'baced09bb80a2e3de0c9b5403311212ef814af108d18963fe269d7ab70e02615'}
assert set(buffs['selected'])==set(selected)
for kind,h in selected.items():
 path=f'assets/{kind}.png';row=buffs['selected'][kind]
 assert row['option']=='J' and row['runtime_path']==path and row['sha256']==h and row['size']==[128,128]
 raw=(p/path).read_bytes()
 assert path not in expected and list(struct.unpack('>II',raw[16:24]))==[128,128] and raw[25]==6
 expected[path]=h
 imp=(p/(path+'.import')).read_text()
 assert 'compress/mode=0' in imp and 'mipmaps/generate=false' in imp and 'process/size_limit=0' in imp
assert len(expected)==230
sound=load(p/'tests/approved_foley_assets.json')
assert len(sound)==21
expected.update({'assets/sfx/'+name:digest for name,digest in sound.items()})
delta=load(p/'tests/runtime_0527_changes.json')
assert len(delta)==90 and len(delta.keys() & expected.keys())==6
expected.update(delta)
actual={f.relative_to(p).as_posix() for f in (p/'assets').rglob('*')
        if f.suffix.lower() in ('.png','.wav') and 'source' not in f.relative_to(p/'assets').parts}
assert actual==set(expected),{'missing':sorted(set(expected)-actual),'unexpected':sorted(actual-set(expected))}
for f,h in expected.items():assert sha(p/f)==h,f
print('Verified 309 PNG and 26 WAV against historical manifests and 0.5.27 changes.')
