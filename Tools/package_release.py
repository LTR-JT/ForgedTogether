from pathlib import Path
import hashlib,json,shutil,sys,tempfile,zipfile
ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/'GitHub/BladesongSDK/Tools'))
from package_mod import package,validate
VERSION=json.loads((ROOT/'ForgedTogether/Source/ForgedTogether/mod.json').read_text())['version']
OUT=ROOT/'outputs/ForgedTogether'/VERSION;OUT.mkdir(parents=True,exist_ok=True)
PREFIX='Bladesong/Binaries/Win64/ue4ss/Mods/'
def write_zip(file,files):
 with zipfile.ZipFile(file,'w',zipfile.ZIP_DEFLATED,compresslevel=9)as z:
  for name,data in sorted(files.items()):z.writestr(name,data)
 with zipfile.ZipFile(file)as z:assert z.testzip() is None
with tempfile.TemporaryDirectory(prefix='forged-together-',dir=ROOT/'work')as temp:
 stage=Path(temp)
 ft=stage/'ForgedTogether';shutil.copytree(ROOT/'ForgedTogether/Source/ForgedTogether',ft,ignore=shutil.ignore_patterns('Data'))
 shutil.copy2(ROOT/'ForgedTogether/README.md',ft/'README.md')
 multi=stage/'MultiBlade';shutil.copytree(ROOT/'MultiBlade/Source/MultiBlade',multi,ignore=shutil.ignore_patterns('Data','multiblade_forge_*.dll'))
 shutil.copy2(ROOT/'ForgedTogether/Integration/multiplayer_adapter.lua',multi/'Scripts/multiplayer_adapter.lua')
 shutil.copy2(ROOT/'MultiBlade/README.md',multi/'README.md')
 framework=stage/'framework'
 shutil.copytree(ROOT/'GitHub/BladesongModFramework/Framework/BladesongModFramework',framework,ignore=shutil.ignore_patterns('Data','job_*.json','bmf-worker.exe','bmf-launch.dll'))
 shutil.copytree(ROOT/'GitHub/BladesongModFramework/Framework/shared/BladesongFramework',framework/'shared')
 shutil.copy2(ROOT/'MultiBlade/Integration/multi_blade_tab.lua',framework/'Scripts/multi_blade_tab.lua')
 shutil.copy2(ROOT/'ForgedTogether/Integration/creative_tab.lua',framework/'Scripts/forged_together_tab.lua')
 (framework/'Scripts/creative_tabs_config.lua').write_text('return {"multi_blade_tab","forged_together_tab"}\n')
 shutil.copy2(ROOT/'GitHub/BladesongModFramework/LICENSE',framework/'LICENSE.txt')
 shutil.copy2(ROOT/'GitHub/BladesongModFramework/THIRD_PARTY_NOTICES.md',framework/'THIRD_PARTY_NOTICES.md')
 combined={}
 component_files={}
 for folder,label in [(framework,'BladesongModFramework'),(ft,'ForgedTogether'),(multi,'ForgeExpanded')]:
  metadata=json.loads((folder/'mod.json').read_text())
  portable=OUT/f"{label}_{metadata['version']}_Package.zip"
  manifest=package(folder,portable);validate(manifest)
  files={}
  with zipfile.ZipFile(portable)as z:
   for name in z.namelist():
    if name=='mod.json':continue
    target=PREFIX+metadata['id']+'/'+name
    if metadata['id']=='BladesongModFramework'and name.startswith('shared/'):target=PREFIX+'shared/BladesongFramework/'+name[7:]
    files[target]=z.read(name)
  raw=(json.dumps(manifest,indent=2)+'\n').encode()
  for name in ['mod.json','bmf-installed.json']:files[PREFIX+metadata['id']+'/'+name]=raw
  files[PREFIX+metadata['id']+'/deployment.json']=json.dumps({'schema_version':1,'owner':'manual','mod_id':metadata['id']}).encode()
  component_files[metadata['id']]=files
  combined.update(files)
  write_zip(OUT/f"{label}_{metadata['version']}_Runtime.zip",files)
 combined['FORGED_TOGETHER_README.md']=(ROOT/'ForgedTogether/README.md').read_bytes()
 write_zip(OUT/f'ForgedTogether_{VERSION}_WithForgeExpanded_TestBundle.zip',combined)
 write_zip(OUT/f'ForgedTogether_{VERSION}_WithFramework_Runtime.zip',{**component_files['BladesongModFramework'],**component_files['ForgedTogether'],'FORGED_TOGETHER_README.md':(ROOT/'ForgedTogether/README.md').read_bytes()})
(OUT/'README.md').write_bytes((ROOT/'ForgedTogether/README.md').read_bytes())
archives=sorted(OUT.glob('*.zip'))
(OUT/'SHA256SUMS.txt').write_text(''.join(hashlib.sha256(p.read_bytes()).hexdigest()+'  '+p.name+'\n'for p in archives))
for p in archives:print(p.relative_to(ROOT),p.stat().st_size)
