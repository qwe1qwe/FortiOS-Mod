#!/usr/bin/env python3
"""tar.xz-Member ersetzen. Nutzung: rebuild_tar.py src.xz dst.xz ./pfad:datei [...]"""
import sys, tarfile, io
src=tarfile.open(sys.argv[1],'r:xz'); dst=tarfile.open(sys.argv[2],'w:xz',preset=9)
repl={a.split(':',1)[0]:open(a.split(':',1)[1],'rb').read() for a in sys.argv[3:]}
done=set()
for ti in src.getmembers():
    f=src.extractfile(ti) if ti.isreg() else None
    if ti.name in repl:
        b=repl[ti.name]; ti.size=len(b); dst.addfile(ti, io.BytesIO(b)); done.add(ti.name)
    elif f is not None: dst.addfile(ti, f)
    else: dst.addfile(ti)
src.close(); dst.close()
missing=set(repl)-done
assert not missing, missing
print('ersetzt:', ', '.join(sorted(done)))
