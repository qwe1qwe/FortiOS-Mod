#!/usr/bin/env python3
"""`.db` und `filechecksum` nachziehen.
Nutzung: update_checks.py db_quelle rootfs.gz flatkc hash_bin.sha256 out_db out_fc"""
import sys, re, json, hashlib, zlib, time
db=open(sys.argv[1]).read()
rootfs=open(sys.argv[2],'rb').read(); fk=open(sys.argv[3],'rb').read()
hb=open(sys.argv[4],'rb').read()
now='/%s +0000'%time.strftime('%Y-%m-%d %H:%M:%S.000000000')
def upd(t,p,d):
    r=re.compile(r'("path": "'+re.escape(p)+r'",\n"time": ")[^"]*("\,\n"size": )\d+(,\n"digests": \[\n\{\n"algorithm": "SHA512",\n"digest": ")[0-9a-f]{128}')
    t,n=r.subn(lambda m:m.group(1)+now+m.group(2)+str(len(d))+m.group(3)+hashlib.sha512(d).hexdigest(),t)
    assert n==1, p
    return t
db=upd(db,'/rootfs.gz',rootfs); db=upd(db,'/flatkc',fk); db=upd(db,'/hash_bin.sha256',hb)
open(sys.argv[5],'w').write(db); json.load(open(sys.argv[5]))
open(sys.argv[6],'w').write('/rootfs.gz,CRC32,0x%08x\n/flatkc,CRC32,0x%08x\n'
    %(zlib.crc32(rootfs)&0xffffffff, zlib.crc32(fk)&0xffffffff))
print('db und filechecksum neu')
