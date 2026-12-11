#!/usr/bin/env python3
"""hash_bin.sha256: Eintraege setzen.
Nutzung: update_hashbin.py eingang ausgang datei:pfad [...]"""
import sys, hashlib
lines=open(sys.argv[1]).read().splitlines()
repl={p:hashlib.sha256(open(f,'rb').read()).hexdigest() for f,p in (a.split(':',1) for a in sys.argv[3:])}
out=[]; hit=set()
for l in lines:
    p=l.split('  ',1)[-1] if '  ' in l else ''
    if p in repl: out.append(repl[p]+'  '+p); hit.add(p)
    else: out.append(l)
for p in sorted(set(repl)-hit): out.append(repl[p]+'  '+p)
open(sys.argv[2],'w').write('\n'.join(out)+'\n')
print('gesetzt:', ', '.join(sorted(repl)))
