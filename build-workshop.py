"""Build separate Workshop authoring content; never calls Steam or installs a mod."""
from pathlib import Path
import argparse, hashlib, json, os, re, shutil, uuid
ROOT=Path(__file__).resolve().parent
import importlib.util
_spec=importlib.util.spec_from_file_location('aces_package_content',ROOT/'tools/package_content.py')
_content=importlib.util.module_from_spec(_spec);_spec.loader.exec_module(_content)

def digest(path):
    h=hashlib.sha256()
    with path.open('rb') as f:
        for chunk in iter(lambda:f.read(1024*1024),b''):h.update(chunk)
    return h.hexdigest()

def write_release_notes(version,target):
    baseline=ROOT/'workshop/steam-baseline.json'
    published=json.loads(baseline.read_text(encoding='utf-8-sig'))['lastPublishedVersion'] if baseline.is_file() else None
    key=lambda v:tuple(map(int,v.split('.')))
    data=b'' if published and key(version)<=key(published) else (ROOT/'release-notes'/(version+'.txt')).read_bytes()
    target.write_bytes(data)
    assert digest(target)==hashlib.sha256(data).hexdigest(),'Release-note export mismatch'


def no_links(path):
    for p in [path,*path.parents]:
        if p.is_symlink() or getattr(p,'is_junction',lambda:False)():raise ValueError('Linked path: '+str(p))

def below(parent,path):
    assert path.resolve().is_relative_to(parent.resolve()) and path.resolve()!=parent.resolve(),'Path escapes intended folder'
    no_links(path)

def inventory(folder):
    return {p.relative_to(folder).as_posix():digest(p) for p in sorted(folder.rglob('*')) if p.is_file()}

def replace_open_target(source,target,backup):
    # Windows may keep the authoring folder itself open. Only add/replace files;
    # source-only removals are allowed after a full backup; runtime removals require a directory swap.
    old=inventory(target);new=inventory(source)
    retired=old.keys()-new.keys()
    for name in retired:
        parts=Path(name).parts
        assert len(parts)>3 and parts[:2]==('Contents','mods') and (_content.source_only(target/'Contents/mods'/parts[2],Path(*parts[3:]).as_posix()) or parts[2]=='F16Falcon' and Path(*parts[3:]).as_posix()=='42/media/lua/server/F16/Canopy.lua'),'Open target removal is not a source-only asset'

    assert not backup.exists(),'Backup already exists'
    shutil.copytree(target,backup)
    assert inventory(backup)==old and inventory(target)==old,'Target changed during backup'
    pending=[];written=[];removed=[]
    try:
        for name,sha in new.items():
            if old.get(name)==sha:continue
            out=target/name;below(target,out);out.parent.mkdir(parents=True,exist_ok=True)
            temp=out.with_name('.aces-update-'+uuid.uuid4().hex);below(target,temp)
            pending.append((name,temp,out))
            shutil.copy2(source/name,temp);assert digest(temp)==sha,'Prepared file hash mismatch'
        for name,temp,out in pending:
            os.replace(temp,out);written.append((name,out))
        for name in retired:
            out=target/name;below(target,out)
            assert digest(out)==old[name],'Source asset changed during deployment'
            out.unlink();removed.append(name)
        assert inventory(target)==new,'Open-target deployment hash mismatch'
    except Exception:
        for name in removed:
            out=target/name;shutil.copy2(backup/name,out)
        for name,out in reversed(written):
            if name in old:
                temp=out.with_name('.aces-rollback-'+uuid.uuid4().hex);below(target,temp)
                shutil.copy2(backup/name,temp);os.replace(temp,out)
            else:out.unlink()
        raise
    finally:
        for _,temp,_ in pending:
            if temp.exists():temp.unlink()

def descriptions():
    path=ROOT/'workshop/localizations.json'
    if not path.exists():return None
    data=json.loads(path.read_text(encoding='utf-8'))
    assert data['primaryLanguage']=='english' and {'english','russian'}<=set(data['languages'])<={'english','russian','schinese'}
    result={}
    for language,entry in data['languages'].items():
        source=ROOT/'workshop'/entry['description'];below(ROOT/'workshop',source)
        text=source.read_text(encoding='utf-8').rstrip()+'\n'
        assert text.strip() and len(text.encode('utf-8'))<8000
        result[language]={'title':entry['title'],'text':text}
    return result

def replace_description(path,text):
    old=path.read_text(encoding='utf-8-sig').splitlines();out=[];added=False
    for line in old:
        if line.startswith('description='):
            if not added:out.extend('description='+part for part in text.rstrip().split('\n'));added=True
        else:out.append(line)
    if not added:out.extend('description='+part for part in text.rstrip().split('\n'))
    path.write_text('\n'.join(out)+'\n',encoding='utf-8')

def export_descriptions(folder,localized):
    folder.mkdir(parents=True,exist_ok=True);result={}
    for language,entry in localized.items():
        path=folder/(language+'.txt');path.write_text(entry['text'],encoding='utf-8',newline='\n')
        result[language]={'title':entry['title'],'descriptionFile':path.name,'sha256':digest(path)}
    (folder/'localizations.json').write_text(json.dumps({'primaryLanguage':'english','languages':result},ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
    return result

def build(workshop_root=None, refresh_description=False):
    localized=descriptions()
    config=json.loads((ROOT/'workshop/package.json').read_text(encoding='utf-8'))
    layout=_content.release_files(ROOT,config['mods'])
    versions=set(); sources={}
    for mod,relative in config['mods'].items():
        src=ROOT/relative;below(ROOT,src);sources[mod]=src
        info=(src/'42/mod.info').read_text(encoding='utf-8')
        assert re.search(r'^id='+re.escape(mod)+r'$',info,re.M)
        versions.add(re.search(r'^modversion=([0-9.]+)$',info,re.M)[1])
    assert len(versions)==1;version=versions.pop()
    dest=ROOT/'build/workshop'/version/config['folder'];below(ROOT/'build',dest)
    stage=dest.parent/('.stage-'+uuid.uuid4().hex);below(ROOT/'build',stage)
    stage.mkdir(parents=True)
    for mod,src in sources.items():
        target=stage/'Contents/mods'/mod
        candidates=[]
        for folder,dirs,files in os.walk(src,followlinks=False):
            here=Path(folder);no_links(here)
            dirs[:]=[d for d in dirs if d!='__pycache__']
            assert not set(dirs)&{'.git','build','private','secrets'}
            for name in files:
                p=here/name;no_links(p)
                if p.suffix=='.pyc':continue
                assert p.suffix.lower() not in {'.exe','.dll','.bat','.app','.dylib','.sh','.so','.zip','.log','.lnk','.pem','.key','.pfx'}
                candidates.append(p.relative_to(src).as_posix())
        generated=ROOT/'build/source-bundles'/version/mod
        for relative,p in _content.distribution(src,candidates,generated,layout[mod]['runtime']).items():
            out=target/relative;out.parent.mkdir(parents=True,exist_ok=True);shutil.copy2(p,out)
    for name in ['workshop.txt','preview.png']:shutil.copy2(ROOT/'workshop'/name,stage/name)
    if localized:replace_description(stage/'workshop.txt',localized['english']['text'])
    expected=inventory(stage)
    if dest.exists():
        old=dest.parent/('previous-'+config['folder']+'-'+uuid.uuid4().hex);below(ROOT/'build',old);dest.rename(old)
    stage.rename(dest)
    manifest={'version':version,'folder':config['folder'],'mods':list(sources),'sha256':expected}
    (dest.parent/(config['folder']+'-manifest.json')).write_text(json.dumps(manifest,indent=2)+'\n',encoding='utf-8')
    write_release_notes(version,dest.parent/(config['folder']+'-changelog.txt'))
    if localized:
        manifest['localizations']=export_descriptions(dest.parent/'Descriptions',localized)
        (dest.parent/(config['folder']+'-manifest.json')).write_text(json.dumps(manifest,indent=2)+'\n',encoding='utf-8')
    print('PREPARED',dest,len(expected),'files')
    if workshop_root:
        wr=Path(workshop_root).resolve();no_links(wr)
        assert wr.is_dir() and wr.name=='Workshop','Expected existing Zomboid Workshop folder'
        target=wr/config['folder'];below(wr,target)
        # Preserve author-entered metadata/ID on subsequent preparations.
        backup=None
        renamed={}
        if target.exists():
            mod_root=target/'Contents/mods'
            installed={p.name for p in mod_root.iterdir()}
            previous=config.get('previousModFolders',{})
            if installed=={previous.get(mod,mod) for mod in sources}:
                renamed={mod:previous[mod] for mod in sources if mod in previous}
            else:
                assert installed==set(sources),'Unexpected existing mod contents'
            first=next(iter(sources))
            old_info=(mod_root/renamed.get(first,first)/'42/mod.info').read_text(encoding='utf-8')
            old_version=re.search(r'^modversion=([0-9.]+)$',old_info,re.M)[1]
            previous_manifest=ROOT/'build/workshop'/old_version/(config['folder']+'-manifest.json')
            old_preview=json.loads(previous_manifest.read_text()).get('sha256',{}).get('preview.png') if previous_manifest.exists() else None
            for name in ['workshop.txt','preview.png']:
                if name=='preview.png' and old_preview and digest(target/name)==old_preview:continue
                if (target/name).exists():shutil.copy2(target/name,dest/name)
            if refresh_description or localized:
                # Approved bilingual sources own the description. Keep every
                # other author-entered field, including the live Workshop ID.
                fresh=['description='+part for part in localized['english']['text'].rstrip().split('\n')] if localized else [line for line in (ROOT/'workshop/workshop.txt').read_text(encoding='utf-8').splitlines() if line.startswith('description=')]
                assert fresh,'Missing source description'
                meta=dest/'workshop.txt';old=meta.read_text(encoding='utf-8-sig').splitlines()
                merged=[];inserted=False
                for line in old:
                    if line.startswith('description='):
                        if not inserted:merged.extend(fresh);inserted=True
                    else:merged.append(line)
                if not inserted:merged.extend(fresh)
                meta.write_text('\n'.join(merged)+'\n',encoding='utf-8')
            backups=wr.parent/'AcesWorkshopBackups';backups.mkdir(exist_ok=True)
            backup=backups/(config['folder']+'-'+uuid.uuid4().hex);below(backups,backup)
        staging_root=wr.parent/'AcesWorkshopBuilds';staging_root.mkdir(exist_ok=True)
        staged=staging_root/('.aces-stage-'+uuid.uuid4().hex);below(staging_root,staged)
        shutil.copytree(dest,staged)
        assert inventory(staged)==inventory(dest),'Staging hash mismatch'
        in_place=False
        if renamed:
            # Move only the renamed mod folders. The optional Java mod can have
            # its unchanged JAR open in a running game.
            moved=[]
            try:
                for mod,old_name in renamed.items():
                    old,new=mod_root/old_name,mod_root/mod
                    below(mod_root,old);below(mod_root,new)
                    old.rename(new)
                    moved.append((mod,old_name))
                replace_open_target(staged,target,backup)
            except Exception:
                for mod,old_name in reversed(moved):
                    (mod_root/mod).rename(mod_root/old_name)
                raise
            for mod,old_name in moved:
                (backup/'Contents/mods'/mod).rename(backup/'Contents/mods'/old_name)
            in_place=True
        elif backup:
            try:target.rename(backup)
            except PermissionError:
                replace_open_target(staged,target,backup);in_place=True
        if in_place:
            below(staging_root,staged);shutil.rmtree(staged)
        else:
            try:
                staged.rename(target);assert inventory(target)==inventory(dest),'Deployment hash mismatch'
            except PermissionError:
                if not backup or target.exists():raise
                # Windows can permit moving the old folder out, yet reject moving a new one in.
                # Restore that directory first, then use the backed-up file transaction.
                backup.rename(target)
                replace_open_target(staged,target,backup)
                below(staging_root,staged);shutil.rmtree(staged)
            except Exception:
                if backup and not target.exists():backup.rename(target)
                raise
        notes=wr.parent/'AcesWorkshopReleaseNotes'/config['folder'];no_links(notes);notes.mkdir(parents=True,exist_ok=True)
        write_release_notes(version,notes/'latest.txt')
        manifest['sha256']=inventory(dest)
        (dest.parent/(config['folder']+'-manifest.json')).write_text(json.dumps(manifest,indent=2)+'\n',encoding='utf-8')
        if localized:
            texts=wr.parent/'AcesWorkshopDescriptions'/config['folder']
            export_descriptions(texts,localized)
            print('LOCALIZED DESCRIPTIONS',texts,'localized texts prepared; separate Steam language fields; no upload')
        print('PLACED',target,'hashes verified; Steam not called')
    return dest

if __name__=='__main__':
    parser=argparse.ArgumentParser();parser.add_argument('--workshop-root');parser.add_argument('--refresh-description',action='store_true');args=parser.parse_args();build(args.workshop_root,args.refresh_description)
