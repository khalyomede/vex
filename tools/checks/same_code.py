# same_code.py <folder> <folder>: whether the C of two folders written by c_of.sh is the same, without its comments
import re,sys,os
from multiprocessing import Pool
pat=re.compile(r'"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'|/\*.*?\*/',re.S)
def strip(p):
    s=open(p,encoding="latin-1").read()
    s=pat.sub(lambda m:" " if m[0].startswith("/*") else m[0],s)
    return [l.rstrip() for l in s.split("\n") if l.strip()]
def one(a): return a[2], strip(a[0])==strip(a[1])
if __name__=="__main__":
    a,b=sys.argv[1:3]; L=[]
    for d,_,fs in os.walk(a):
        for f in fs:
            if f.endswith(".c"):
                r=os.path.relpath(os.path.join(d,f),a); L.append((os.path.join(a,r),os.path.join(b,r),r))
    with Pool(4) as p: R=p.map(one,L,8)
    bad=[r for r,ok in R if not ok]; print(len(R),"files,",len(bad),"with other code",bad[:5])
