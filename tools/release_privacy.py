from pathlib import Path
import re,gzip,io,zlib,zipfile
SECRET=re.compile(rb"gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|AKIA[0-9A-Z]{16}|-----BEGIN (?:RSA |EC |OPENSSH )?PRIVATE KEY-----")
PERSONAL=re.compile(rb"[A-Za-z]:[\\/]+(?:Users|SteamLibrary|Program Files(?: \(x86\))?)[\\/]|/(?:home|Users)/[^/\s]+/",re.I)
LIMIT=256*1024*1024

def expanded(data):
 if data.startswith(b'\x28\xb5\x2f\xfd'):
  import zstandard
  with zstandard.ZstdDecompressor().stream_reader(io.BytesIO(data),read_across_frames=True)as reader:result=reader.read(LIMIT+1)
 elif data.startswith(b'\x1f\x8b'):
  with gzip.GzipFile(fileobj=io.BytesIO(data))as reader:result=reader.read(LIMIT+1)
 else:result=data
 if len(result)>LIMIT:raise ValueError('Oversized audit input')
 return result

def scan(data,name):
 raw=expanded(data)
 for sample in [raw,raw.decode('utf-16-le',errors='ignore').encode('utf8'),raw.decode('utf-16-be',errors='ignore').encode('utf8')]:
  if SECRET.search(sample):raise ValueError('Credential marker in '+name)
  if PERSONAL.search(sample):raise ValueError('Private filesystem metadata in '+name)
 if data.startswith(b'PK\x03\x04'):
  with zipfile.ZipFile(io.BytesIO(data))as archive:
   if sum(item.file_size for item in archive.infolist())>LIMIT:raise ValueError('Oversized archive audit input')
   for item in archive.infolist():
    if not item.is_dir():scan(archive.read(item),name+'!'+item.filename)
 if data.startswith(b'\x89PNG\r\n\x1a\n'):
  at=8
  while at+12<=len(data):
   n=int.from_bytes(data[at:at+4],'big');kind=data[at+4:at+8];body=data[at+8:at+8+n];at+=12+n
   if kind in {b'tEXt',b'eXIf',b'iTXt'} and (SECRET.search(body)or PERSONAL.search(body)):raise ValueError('Private image metadata in '+name)
   if kind==b'zTXt':
    text=zlib.decompress(body.split(b'\0',1)[1][1:]);scan(text,name+' metadata')
 return data

def source_bytes(path,relative):
 data=path.read_bytes()
 # Public upstream logging defaults contain absolute author-machine paths.
 if relative.endswith(('source-flightgear/f16-base.xml','source-flightgear/f16b40.xml')):
  data=re.sub(rb'(<filename[^>]*>)[^<]+(</filename>)',rb'\1flight-log.csv\2',data)
  data=re.sub(rb'(<output\s+name=")[^"]+(")',rb'\1flight-log.csv\2',data)
 if path.suffix.lower()=='.blend':
  data=expanded(data);pieces=[];at=0
  for match in PERSONAL.finditer(data):
   if match.start()<at:continue
   end=data.find(b'\0',match.start())
   if end<0 or end-match.start()>8192:raise ValueError('Unrecognised private Blender metadata')
   # Fixed-width C string: replace only the path, leaving block sizes/pointers intact.
   pieces.append(data[at:match.start()]);pieces.append(b'//'+b'\0'*(end-match.start()-2));at=end
  if pieces:data=b''.join(pieces)+data[at:]
 scan(data,relative);return data
