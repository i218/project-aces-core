"""Explicit runtime/source layouts, consolidated licensing and release privacy gate."""
from pathlib import Path
import hashlib,importlib.util,json
_spec=importlib.util.spec_from_file_location('aces_release_privacy',Path(__file__).with_name('release_privacy.py'))
_privacy=importlib.util.module_from_spec(_spec);_spec.loader.exec_module(_privacy)
ARCHIVE='common/AcesSourceAssets.tar.gz';NOTICE='common/SOURCE-ASSETS.txt'
PERMISSION="""PROJECT ACES — PERMISSIONS AND THIRD-PARTY NOTICES

Original Project Aces code, branding and artwork:
Copyright Project Aces contributors. All rights reserved except as stated here.

You may download, install and play Project Aces Core. Please obtain prior permission
from the Project Aces authors to redistribute the mod, include it in a modpack,
or publish a patch or modified version that uses these original materials.
Ask via https://github.com/i218/ZomboidAcesCore/issues

Third-party materials remain governed by their own terms. These restrictions
do not limit rights granted by those licenses, applicable copyright exceptions
or the GitHub Terms of Service.

Source downloads are separate GitHub Release assets. The game package contains no development working files or embedded source archives.
"""
SOURCE_TYPES={'.py','.java','.ps1','.cs','.json','.xml','.ac','.blend','.png','.jpg','.jpeg','.wav','.ogg','.nas','.txt','.md','.lua','.x','.frag','.vert','.glsl','.h','.info','.license'}
MEDIA={'lua':{'.lua','.json'},'scripts':{'.txt'},'models_X':{'.x'},'models':{'.txt'},'textures':{'.png'},'ui':{'.png','.json'},'sound':{'.ogg','.wav'},'shaders':{'.frag','.vert','.glsl','.h'},'java':{'.jar'},'AnimSets':{'.xml'}}
def legal(name):return name.lower().startswith(('license','copying','copyright','authors'))or name=='THIRD-PARTY-NOTICES.md'
def source_only(root,relative):
 p=Path(relative);parts=p.parts
 if relative=='42/media/ui/VSCMenuBackground/source.json':return True
 if relative=='common/info.license':return False
 if relative in {'42/mod.info','common/mod.info','common/icon.png','common/poster.png'}:return False
 if len(parts)>=3 and parts[0]in {'42','common'} and parts[1]=='media':
  if len(parts)==3:return p.name not in {'sandbox-options.txt','registries.lua'}
  if parts[2]=='models'and p.suffix=='.txt'and(root/(parts[0]+'/media/models_X')/p.with_suffix('.x').name).is_file():return True
  return p.suffix not in MEDIA.get(parts[2],set())
 return True

def checked(root,relative):
 p=root/relative
 if p.is_symlink()or not p.is_file()or not p.resolve().is_relative_to(root.resolve())or '..'in Path(relative).parts:raise ValueError('Invalid package path: '+relative)
 for parent in p.parents:
  if parent==root.parent:break
  if parent.is_symlink()or getattr(parent,'is_junction',lambda:False)():raise ValueError('Linked package path')
 return p

def license_file(root,paths,generated):
 existing=root/'common/info.license'
 if existing.is_file():return existing
 chunks=[PERMISSION];seen=set()
 for relative in sorted(paths):
  if not legal(Path(relative).name):continue
  p=checked(root,relative);data=p.read_bytes();sha=hashlib.sha256(data).digest()
  if sha in seen:continue
  seen.add(sha);text=data.decode('utf-8-sig',errors='strict')
  chunks.append('\n'+'='*72+'\n'+relative+'\n'+'='*72+'\n'+text)
 data=('\n'.join(chunks).rstrip()+'\n').encode('utf8');_privacy.scan(data,'info.license')
 out=generated/'common/info.license';out.parent.mkdir(parents=True,exist_ok=True);out.write_bytes(data);return out

def release_files(repo,mods):
 layout=json.loads((Path(repo)/'workshop/release-files.json').read_text(encoding='utf-8'))
 if set(layout)!=set(mods):raise ValueError('Release file inventory does not match the configured mods')
 for mod,files in layout.items():
  if set(files)!={'runtime','source'}:raise ValueError('Invalid release file inventory for '+mod)
  runtime,source=files['runtime'],files['source']
  if (not isinstance(runtime,list) or not isinstance(source,list)
      or any(not isinstance(name,str) for name in runtime+source)
      or len(set(runtime+source))!=len(runtime)+len(source)):
   raise ValueError('Invalid or duplicate release files for '+mod)
 return layout

def selected(available,required):
 missing=set(required)-set(available)
 if missing:raise ValueError('Missing approved release files: '+', '.join(sorted(missing)))
 return sorted(required)

def distribution(root,paths,generated,allowed):
 root=Path(root);paths=list(paths);generated=Path(generated)if generated else root.parent/'generated-release';runtime={}
 for relative in selected(paths,allowed):
  relative=Path(relative).as_posix();p=checked(root,relative)
  if source_only(root,relative):raise ValueError('Source file approved as runtime: '+relative)
  _privacy.scan(p.read_bytes(),relative);runtime[relative]=p
 runtime['common/info.license']=license_file(root,paths,generated)
 return runtime

def source_entries(repo,tracked,mods,generated,layout):
 repo=Path(repo);generated=Path(generated);entries={}
 root_files={'LICENSE.md','build-workshop.py','build-render.ps1','tools/package_content.py','tools/release_privacy.py','tools/github-release.py','workshop/package.json','workshop/release-files.json','workshop/steam-baseline.json','workshop/localizations.json','workshop/workshop.txt','workshop/preview.png','workshop/descriptions/english.txt','workshop/descriptions/russian.txt','workshop/descriptions/schinese.txt',f'release-notes/{generated.name}.txt'}
 approved=root_files.intersection(tracked)
 for mod,base in mods.items():
  runtime=layout[mod]['runtime']
  source=layout[mod]['source']
  selected(tracked,[base+'/'+name for name in runtime+source])
  for name in runtime:
   if Path(name).suffix.lower() in SOURCE_TYPES:approved.add(base+'/'+name)
  for name in source:
   if Path(name).suffix.lower() not in SOURCE_TYPES:raise ValueError('Unsupported approved source file: '+name)
   approved.add(base+'/'+name)
 for name in sorted(approved):
  p=checked(repo,name);data=_privacy.source_bytes(p,name)
  if data!=p.read_bytes():
   copy=generated/'sanitized'/name;copy.parent.mkdir(parents=True,exist_ok=True);copy.write_bytes(data);p=copy
  entries[name]=p
 for mod,base in mods.items():
  paths=[n[len(base)+1:]for n in tracked if n.startswith(base+'/')]
  entries[base+'/common/info.license']=license_file(repo/base,paths,generated/mod)
 readme=generated/'README-SOURCES.txt';readme.parent.mkdir(parents=True,exist_ok=True)
 readme.write_text('Project Aces release sources\nRuntime code, preferred asset inputs, conversion tools and required build metadata are included.\nLocal agent instructions, investigation notes, screenshots, previews, logs, caches and unrelated build outputs are excluded.\nPublic upstream logging paths and Blender browser-path metadata have been neutralised in release copies only. Repository originals are retained.\nUse the source-tools under each mod for asset regeneration and build-workshop.py for the runtime layout. Java builds use build-render.ps1 and a local game/Zombie Buddy SDK.\nSee each mod common/info.license for permissions and all third-party notices.\n',encoding='utf8')
 entries['README-SOURCES.txt']=readme
 return entries
