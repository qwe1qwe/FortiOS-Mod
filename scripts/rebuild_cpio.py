#!/usr/bin/env python3
"""Cpio-Member ersetzen, Padding nach den Daten. Nutzung: rebuild_cpio.py src dst pfad:datei [...]"""
import sys
d=open(sys.argv[1],'rb').read()
repl={a.split(':',1)[0]:open(a.split(':',1)[1],'rb').read() for a in sys.argv[3:]}
out=bytearray(); i=0; done=set()
while True:
    assert d[i:i+6]==b'070701', hex(i)
    f=[int(d[i+6+j*8:i+14+j*8],16) for j in range(13)]
    ns,size=f[11],f[6]; name=d[i+110:i+110+ns-1].decode('latin1')
    hdr=bytearray(d[i:i+110]); off=(i+110+ns+3)&~3; data=d[off:off+size]
    if name in repl: data=repl[name]; done.add(name); hdr[54:62]=b'%08X'%len(data)
    out+=hdr+d[i+110:i+110+ns]
    out+=b'\0'*((4-(len(out)%4))%4)
    out+=data
    out+=b'\0'*((4-(len(out)%4))%4)
    i=(off+size+3)&~3
    if name=='TRAILER!!!': break
assert done==set(repl), set(repl)-done
assert d[i:].strip(b'\0')==b'', 'Rest nach TRAILER nicht null'
open(sys.argv[2],'wb').write(out)
print('ersetzt:', ', '.join(sorted(done)), 'groesse', len(out))
