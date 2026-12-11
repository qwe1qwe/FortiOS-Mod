#!/usr/bin/env python3
"""ramdisk_size im flatkc-Header aendern. Nutzung: patch_cmdline.py flatkc alt neu out"""
import sys
d=bytearray(open(sys.argv[1],'rb').read())
old=sys.argv[2].encode(); new=sys.argv[3].encode()
L=int.from_bytes(d[0x58:0x5c],'little')
cmd=bytes(d[0x5c:0x5c+L]); assert old in cmd, cmd[:60]
cmd=cmd.replace(old,new)
assert len(cmd)<=0x200-0x5c, 'Cmdline zu lang'
d[0x5c:0x200]=cmd+b'\0'*(0x200-0x5c-len(cmd))
d[0x58:0x5c]=len(cmd).to_bytes(4,'little'); d[0x04:0x08]=(0x5c+len(cmd)).to_bytes(4,'little')
open(sys.argv[4],'wb').write(d)
print('cmdline',len(cmd),'Byte')
