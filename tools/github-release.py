"""Package one push head; optionally publish it through the runner's GitHub CLI.
No game installation, compilation, Workshop staging or third-party downloads.
"""
import argparse, hashlib, json, os, re, subprocess, zipfile
from pathlib import Path, PurePosixPath
ROOT=Path(__file__).resolve().parents[1]
import importlib.util
_spec=importlib.util.spec_from_file_location('aces_package_content',ROOT/'tools/package_content.py')
_content=importlib.util.module_from_spec(_spec);_spec.loader.exec_module(_content)

def git(*args):
    return subprocess.check_output(['git','-c','safe.directory='+ROOT.as_posix(),'-C',str(ROOT),*args]).decode().strip()

def markdown(text):
    for n in range(1,4):
        text=re.sub(r'\[h'+str(n)+r'\](.*?)\[/h'+str(n)+r'\]',lambda m:'#'*n+' '+m[1],text,flags=re.S)
    text=text.replace('[hr][/hr]','\n---\n').replace('[*]','- ')
    text=re.sub(r'\[/?(?:list|olist)\]','',text)
    text=re.sub(r'\[b\](.*?)\[/b\]',r'**\1**',text,flags=re.S)
    text=re.sub(r'\[i\](.*?)\[/i\]',r'*\1*',text,flags=re.S)
    text=re.sub(r'\[url=([^\]]+)\](.*?)\[/url\]',r'[\2](\1)',text,flags=re.S)
    return text.strip()+'\n'

def notes(before,head,version):
    config=ROOT/'workshop/package.json'
    if config.is_file() and json.loads(config.read_text()).get('cumulativeReleaseNotes'):
        return markdown((ROOT/'release-notes'/(version+'.txt')).read_text(encoding='utf-8-sig'))
    paths=[]
    if before and re.fullmatch(r'[0-9a-f]{40}',before) and set(before)!={'0'}:
        # Branch creation/force-push may leave no old commit in the fetched history.
        result=subprocess.run(['git','-c','safe.directory='+ROOT.as_posix(),'-C',str(ROOT),'cat-file','-e',before+'^{commit}'],capture_output=True)
        if result.returncode==0:
            paths=[p for p in git('diff','--name-only',before,head,'--','release-notes/').splitlines()
                   if re.fullmatch(r'release-notes/\d+\.\d+\.\d+\.txt',p) and (ROOT/p).is_file()]
    current='release-notes/'+version+'.txt'
    if current not in paths:paths.append(current)
    baseline=ROOT/'workshop/steam-baseline.json'
    if baseline.is_file():
        published=tuple(map(int,json.loads(baseline.read_text())['lastPublishedVersion'].split('.')))
        paths=[p for p in paths if tuple(map(int,Path(p).stem.split('.')))>published] or [current]
    paths.sort(key=lambda p:tuple(map(int,Path(p).stem.split('.'))))
    versions=[tuple(map(int,Path(p).stem.split('.'))) for p in paths]
    if versions and all(v[:2]==versions[0][:2] for v in versions):
        cumulative=ROOT/'release-notes'/f'batch-{versions[0][2]}-{versions[-1][2]}.txt'
        if cumulative.is_file():return markdown(cumulative.read_text(encoding='utf-8-sig'))
    return '\n---\n\n'.join(markdown((ROOT/p).read_text(encoding='utf-8-sig')) for p in paths)

def source_commit(head,entries,out):
    env=dict(os.environ,GIT_INDEX_FILE=str((out/'sources.index').resolve()))
    command=['git','-c','safe.directory='+ROOT.as_posix(),'-C',str(ROOT)]
    subprocess.run(command+['read-tree','--empty'],env=env,check=True,capture_output=True)
    rows=[]
    for name,src in sorted(entries.items()):
        blob=subprocess.check_output(command+['hash-object','-w','--stdin'],input=src.read_bytes()).decode().strip()
        rows.append(('100644 '+blob+'\t'+name+'\0').encode())
    subprocess.run(command+['update-index','-z','--index-info'],env=env,input=b''.join(rows),check=True,capture_output=True)
    tree=subprocess.check_output(command+['write-tree'],env=env).decode().strip()
    date=git('show','-s','--format=%cI',head)
    env.update(GIT_AUTHOR_NAME='Project Aces release',GIT_COMMITTER_NAME='Project Aces release',GIT_AUTHOR_EMAIL='release@project-aces.invalid',GIT_COMMITTER_EMAIL='release@project-aces.invalid',GIT_AUTHOR_DATE=date,GIT_COMMITTER_DATE=date)
    return subprocess.check_output(command+['commit-tree',tree],env=env,input=('Filtered release sources for '+head+'\n').encode()).decode().strip()

def package(before='',expected_head=''):
    head=git('rev-parse','HEAD')
    if expected_head and head!=expected_head:raise ValueError('Checkout does not match the push head')
    config=json.loads((ROOT/'workshop/package.json').read_text())
    tracked=git('ls-files','-z').split('\0');tracked=set(p for p in tracked if p)
    mods=config['mods'];layout=_content.release_files(ROOT,mods);versions=[];entries={};title=None
    for name,source in mods.items():
        if not re.fullmatch(r'[A-Za-z0-9_-]+',name):raise ValueError('Invalid mod ID')
        source=PurePosixPath(source)
        if source.is_absolute() or '..' in source.parts:raise ValueError('Unsafe package path')
        source=source.as_posix().rstrip('/')
        info=(ROOT/source/'42/mod.info').read_text(encoding='utf-8-sig')
        versions.append(re.search(r'^modversion=(\d+\.\d+\.\d+)\s*$',info,re.M)[1])
        title=title or re.search(r'^name=(.+)$',info,re.M)[1].strip()
        if info!=(ROOT/source/'common/mod.info').read_text(encoding='utf-8-sig'):raise ValueError('Mod metadata differs')
        paths=[p[len(source)+1:] for p in tracked if p.startswith(source+'/')]
        generated=ROOT/'build/source-bundles'/versions[-1]/name
        for relative,src in _content.distribution(ROOT/source,paths,generated,layout[name]['runtime']).items():
            target='Contents/mods/'+name+'/'+relative
            if target in entries:raise ValueError('Duplicate archive entry')
            entries[target]=src
    if len(set(versions))!=1:raise ValueError('Pack versions differ')
    version=versions[0];tag='v'+version+'-'+head[:12]
    out=ROOT/'build/github-release'/head;out.mkdir(parents=True,exist_ok=True)
    archive=out/(config['folder']+'-'+version+'-'+head[:12]+'.zip')
    manifest={}
    with zipfile.ZipFile(archive,'w',compression=zipfile.ZIP_DEFLATED,compresslevel=6) as z:
        for target,src in sorted(entries.items()):
            data=src.read_bytes();manifest[target]=hashlib.sha256(data).hexdigest()
            info=zipfile.ZipInfo(target,(2000,1,1,0,0,0));info.compress_type=zipfile.ZIP_DEFLATED;info.external_attr=0o100644<<16
            z.writestr(info,data,compresslevel=6)
    with zipfile.ZipFile(archive) as z:
        if set(z.namelist())!=set(entries):raise ValueError('Archive membership mismatch')
        for name,want in manifest.items():
            if hashlib.sha256(z.read(name)).hexdigest()!=want:raise ValueError('Archive hash mismatch: '+name)
    source_archive=out/(config['folder']+'-'+version+'-'+head[:12]+'-sources.zip')
    source_entries=_content.source_entries(ROOT,tracked,mods,ROOT/'build/release-source-files'/version,layout)
    with zipfile.ZipFile(source_archive,'w',compression=zipfile.ZIP_DEFLATED,compresslevel=6) as z:
        for relative,src in sorted(source_entries.items()):
            info=zipfile.ZipInfo(relative,(2000,1,1,0,0,0));info.compress_type=zipfile.ZIP_DEFLATED;info.external_attr=0o100644<<16
            z.writestr(info,src.read_bytes(),compresslevel=6)
    snapshot=source_commit(head,source_entries,out)
    sums=out/'SHA256SUMS.txt';sums.write_text(''.join(hashlib.sha256(p.read_bytes()).hexdigest()+'  '+p.name+'\n' for p in (archive,source_archive)),encoding='ascii')
    hashes=out/'manifest.json';hashes.write_text(json.dumps({'commit':head,'sourceCommit':snapshot,'version':version,'sha256':manifest},indent=2)+'\n')
    body=out/'release-notes.md';body.write_text(notes(before,head,version),encoding='utf-8')
    result={'commit':head,'sourceCommit':snapshot,'version':version,'tag':tag,'title':title+' '+version+' ('+head[:7]+')',
            'assets':[str(archive),str(source_archive),str(sums),str(hashes)],'notes':str(body)}
    (out/'release.json').write_text(json.dumps(result,indent=2)+'\n')
    print('Verified',len(entries),'mod files at push head',head,'->',archive.name)
    return result

def gh(*args,check=True):
    return subprocess.run(['gh',*args],check=check,capture_output=True,text=True)

def prune_older(release,repo):
    policy=ROOT/'workshop/release-policy.json'
    if not policy.is_file() or json.loads(policy.read_text()).get('retireOlderAtVersion')!=release['version']:return []
    current=json.loads(gh('api','repos/'+repo+'/releases/tags/'+release['tag']).stdout)
    if current.get('draft')or not current.get('published_at'):raise ValueError('New release is not published; preserving old releases')
    assets={a['name']:a for a in current.get('assets',[])}
    for path in map(Path,release['assets']):
        a=assets.get(path.name);want='sha256:'+hashlib.sha256(path.read_bytes()).hexdigest()
        if not a or a.get('digest')!=want or a.get('size')!=path.stat().st_size:raise ValueError('New release assets not verified; preserving old releases')
    pages=json.loads(gh('api','--paginate','--slurp','repos/'+repo+'/releases?per_page=100').stdout)
    deleted=[]
    for older in [item for page in pages for item in page]:
        stamp=older.get('published_at')or older.get('created_at')
        if older['id']==current['id']or older.get('tag_name')==release['tag']or not stamp or stamp>current['published_at']:continue
        identifier=older['id']
        if not isinstance(identifier,int)or identifier<=0:raise ValueError('Invalid release ID')
        gh('api','-X','DELETE','repos/'+repo+'/releases/'+str(identifier));deleted.append(older['tag_name'])
    print('Retired older releases after verifying new assets:',len(deleted))
    return deleted

def push_source_tag(target,tag):
    gh('auth','setup-git')
    subprocess.run(['git','-c','safe.directory='+ROOT.as_posix(),'-C',str(ROOT),'push','origin',target+':refs/tags/'+tag],check=True)

def publish(release):
    repo=os.environ['GITHUB_REPOSITORY']
    if not re.fullmatch(r'[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+',repo):raise ValueError('Invalid repository')
    tag=release['tag'];head=release['commit'];target=release.get('sourceCommit',head)
    existing=gh('release','view',tag,'--repo',repo,'--json','isDraft,assets',check=False)
    if existing.returncode==0:
        ref=json.loads(gh('api','repos/'+repo+'/git/ref/tags/'+tag).stdout)
        if ref['object']['type']!='commit' or ref['object']['sha']!=target:raise ValueError('Release tag points at another commit')
        info=json.loads(existing.stdout)
        if not info['isDraft']:
            names={a['name'] for a in info['assets']}
            if not {Path(p).name for p in release['assets']}<=names:raise ValueError('Published release is incomplete; refusing silent replacement')
            print('Release already published for this push; no duplicate created:',tag);prune_older(release,repo);return
    else:
        if target!=head:push_source_tag(target,tag)
        # Creation failures (including authentication/network errors) remain failures.
        gh('release','create',tag,'--repo',repo,'--target',target,'--title',release['title'],
           '--notes-file',release['notes'],'--draft')
    gh('release','upload',tag,*release['assets'],'--repo',repo,'--clobber')
    # Another push can finish first. Never mark an older build as the latest one.
    branch=os.environ.get('RELEASE_BRANCH','main')
    current=gh('api','repos/'+repo+'/commits/'+branch,'--jq','.sha').stdout.strip()
    gh('release','edit',tag,'--repo',repo,'--draft=false','--latest='+str(current==head).lower())
    print('Published one release for push head:',tag)
    prune_older(release,repo)

if __name__=='__main__':
    p=argparse.ArgumentParser();p.add_argument('--before',default='');p.add_argument('--head',default='');p.add_argument('--publish',action='store_true');a=p.parse_args()
    result=package(a.before,a.head)
    if a.publish:publish(result)
