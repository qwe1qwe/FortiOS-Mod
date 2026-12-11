#!/bin/sh
# Image bauen. Nutzung: assemble.sh orig.dec ext3 out.out outerkey trailer.bin orig.out
set -e
[ -f "$6" ] || { echo "Original-.out fehlt (6. Argument)"; exit 1; }
python3 - "$1" "$2" "$3" <<'PY'
import sys
d=open(sys.argv[1],'rb').read(); e=open(sys.argv[2],'rb').read()
assert len(e)==268435456, len(e)
open(sys.argv[3],'wb').write(d[:512]+e+d[268435968:])
print('montiert', len(d[:512]+e+d[268435968:]))
PY
python3 "$(dirname "$0")/fortipack.py" "$3" "$3.packed" "$4" "$5" "$6"
mv "$3.packed" "$3"
echo "gepackt: $3"
