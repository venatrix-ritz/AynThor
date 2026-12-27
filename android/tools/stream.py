"""stream.py SRC DST: copy a folder to the Thor through its own storage, then compare every sha256.

THOR is the adb address (ip:port). adb push cannot write to the Linux drive, and adb exec-in loses the end of a stream on Windows."""
import hashlib,os,shlex,shutil,subprocess,sys,tarfile,tempfile,time
from concurrent.futures import ThreadPoolExecutor
A=['adb','-s',os.environ['THOR']]; src,dst=sys.argv[1],sys.argv[2]; q=shlex.quote; BIG=512<<20; CH=2<<30
def sh(c,t=3600): return subprocess.run(A+['shell',c],capture_output=True,timeout=t).stdout.decode('utf-8','replace').replace('\r','')
PC=os.path.join(tempfile.mkdtemp(),'piece.bin'); TH='/data/local/tmp/piece.bin'
def push(local):
    """adb push into the Thor's own storage: reliable, and a dropped link only repeats this piece"""
    n=os.path.getsize(local)
    for t in range(10):
        r=subprocess.run(A+['push',local,TH],capture_output=True,text=True)
        if r.returncode==0 and sh(f'stat -c %s {TH}').strip()==str(n): return
        time.sleep(5); subprocess.run(['adb','connect',A[2]],capture_output=True)
    sys.exit('push failed: '+r.stderr[-300:])
files=[]
for d,_,fs in os.walk(src):
    for f in fs:
        p=os.path.join(d,f); files.append((os.path.relpath(p,src).replace('\\','/'),os.path.getsize(p)))
total=sum(s for _,s in files)
def remote(what):
    o=sh(f"cd {q(dst)} && find . -type f -print0 | xargs -0 {what}"); r={}
    for l in o.splitlines():
        a,_,b=l.partition(' '); r[b.strip().lstrip('*')[2:]]=a
    return r
def sizes(): return {k:int(v) for k,v in remote('stat -c "%s %n"').items() if v.isdigit()}
def tarfile_to(batch):
    with tarfile.open(PC,'w',format=tarfile.GNU_FORMAT) as t:
        for r,z in batch:
            i=tarfile.TarInfo('./'+r); i.size=z; i.mode=0o666; i.mtime=int(os.path.getmtime(os.path.join(src,r)))
            with open(os.path.join(src,r),'rb') as f: t.addfile(i,f)
def part(r,off,n):
    p=os.path.join(src,r)
    if off==0 and n==os.path.getsize(p): return p
    with open(p,'rb') as f, open(PC,'wb') as o:
        f.seek(off)
        while n>0:
            x=f.read(min(n,8<<20)); n-=len(x); o.write(x)
    return PC
sh(f'mkdir -p {q(dst)}'); t0=time.time(); sent=0
for attempt in range(6):
    have=sizes(); todo=[(r,s) for r,s in files if have.get(r)!=s]
    if not todo: break
    if attempt: print('again:',len(todo),'files',flush=True); time.sleep(6); subprocess.run(['adb','connect',A[2]],capture_output=True)
    small=[x for x in todo if x[1]<BIG]; batch=[]; n=0
    for x in small+[None]:
        if x is None or n+(x[1] if x else 0)>BIG:
            if batch:
                tarfile_to(batch); push(PC); sh(f'cd {q(dst)} && tar xf {TH}'); sent+=n
            batch=[]; n=0
        if x: batch.append(x); n+=x[1]
    for r,s in todo:
        if s<BIG: continue
        p=f'{dst}/{r}'; sh(f'mkdir -p {q(os.path.dirname(p))}'); off=have.get(r,0)//CH*CH if have.get(r,0)<s else 0
        while off<s:
            k=min(CH,s-off)
            push(part(r,off,k)); sh(f'touch {q(p)}; truncate -s {off} {q(p)}; dd if={TH} bs=1M 2>/dev/null >> {q(p)}')
            off+=k; sent+=k
sh(f'rm -f {TH}'); shutil.rmtree(os.path.dirname(PC)); dt=time.time()-t0; print(f'{sent/1e9:.2f} GB in {dt:.0f} s, {sent/1e6/max(dt,1):.0f} MB/s',flush=True)
def h(r):
    m=hashlib.sha256()
    with open(os.path.join(src,r),'rb') as f:
        while b:=f.read(4<<20): m.update(b)
    return r,m.hexdigest()
with ThreadPoolExecutor(5) as ex:
    fut=ex.submit(remote,'sha256sum'); pc=dict(ex.map(h,[r for r,_ in files])); th=fut.result()
bad=[r for r in pc if th.get(r)!=pc[r]]
for r in bad: sh(f'rm -f {q(dst+"/"+r)}') # the next run sends it again
print(f'{os.path.basename(dst)}: {len(pc)} files, {total/1e9:.2f} GB, different: {len(bad)}',*bad[:5],flush=True); sys.exit(bool(bad))
