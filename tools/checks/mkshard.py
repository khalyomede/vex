# the project's tests/run.sh, split in parts: uses the vexc already built in /b, and runs only its share of the names
# mkshard.py <repository> <script to write>
import re, sys
s=open(sys.argv[1]+'/tests/run.sh').read()
a=s.index('mkdir "$work/compiler"\n'); b=s.index('\nfi\n',a)+4
s=s[:a]+'mkdir "$work/compiler" && cp /b/vexc "$work/compiler/"\n'+s[b:]
m=re.search(r'^selected\(\) \{\n',s,re.M); assert m
s=s[:m.end()]+'  [ $(( $(printf %s "$1" | cksum | cut -d" " -f1) % SHARDS )) -eq "$SHARD" ] || return 1\n'+s[m.end():]
# run.sh sets VEX_CFLAGS itself: what the caller asks for, like -DVEX_USE_POLL, goes after it
c='-fno-omit-frame-pointer -g"'; assert s.count(c)==1; s=s.replace(c,'-fno-omit-frame-pointer -g $VEX_CFLAGS"')
open(sys.argv[2],'w').write(s)
