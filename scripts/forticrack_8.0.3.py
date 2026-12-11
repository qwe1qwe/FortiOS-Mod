#!/usr/bin/env python3
# FortiOS 8.0.x .out decryptor (self-contained, build-independent)
# Outer XOR layer: Bishop Fox forticrack algorithm (via hacefresko/forticrack_v8).
# rootfs layer   : forticrack_v8's FORT-RC4 + RSA-signature logic, BUT the embedded
#                  RSA public key is located content-based (DER structure search),
#                  so no hardcoded per-build kernel addresses are needed.
# Usage: python3 forticrack_8.0.3.py <.out> [FGT|FFW]
# Requires: gunzip, debugfs (e2fsprogs), cpio, xz/tar; pip: pycryptodome not needed.
import sys,os,re,subprocess,functools,multiprocessing,hashlib,gzip,tempfile

BLOCK=512
def load(out):
    return subprocess.run(["gunzip","-c","-f",out],capture_output=True).stdout
def valid_key(k):
    if len(k)!=32: return False
    try: s=k.decode("ascii")
    except: return False
    return all(re.match(r"[0-9A-Za-z]",c) for c in s)
def derive_byte(ko,cb,pcb,pt): return ((pcb^(pt+ko)^cb)+256)&0xFF
def derive_block_key(ct):
    key=bytearray()
    for i in range(32):
        ko=(i+16)%32; po=i+48
        key.append(derive_byte(ko,ct[po],ct[po-1],0))
    key=key[16:]+key[:16]
    return bytes(key) if valid_key(key) else None
def decrypt_block(ct,key):
    out=bytearray(); ko=0; prev=0xFF
    for i in range(min(len(ct),BLOCK)):
        cb=ct[i]; x=((prev^cb^key[ko])-ko+256)&0xFF
        out.append(x); ko=(ko+1)&0x1F; prev=cb
    return bytes(out)
def find_key(ct):
    for b in range(0,40000):
        blk=ct[b*BLOCK:b*BLOCK+80]
        if len(blk)<80: break
        k=derive_block_key(blk)
        if k:
            # validate: header magic ff00aa55 somewhere in first blocks after decrypt
            return k
    return None
def decrypt_all(ct,key,outf):
    nb=(len(ct)+BLOCK-1)//BLOCK
    with multiprocessing.Pool() as p:
        res=p.map(functools.partial(decrypt_block,key=key),
                  [ct[i*BLOCK:i*BLOCK+BLOCK] for i in range(nb)])
    open(outf,"wb").write(b"".join(res))

def ext3_dump(img,name,dst):
    # partition (ext3) starts at offset 512
    with open(img,"rb") as f: f.seek(512); part=f.read()
    tf=tempfile.NamedTemporaryFile(delete=False); tf.write(part); tf.close()
    subprocess.run(["debugfs","-R","dump /%s %s"%(name,dst),tf.name],
                   capture_output=True)
    os.unlink(tf.name)

def kernel_raw(flatkc):
    o=flatkc.find(b"\x1f\x8b")
    return subprocess.run(["gunzip","-c"],input=flatkc[o:],capture_output=True).stdout

def parse_der(d):
    def tl(p):
        t=d[p];p+=1;l=d[p];p+=1
        if l&0x80:
            nb=l&0x7f;l=int.from_bytes(d[p:p+nb],'big');p+=nb
        return t,l,p
    t,l,p=tl(0); assert t==0x30
    t,l,p=tl(p); assert t==0x02
    nb=d[p:p+l]; p+=l
    if nb[0]==0: nb=nb[1:]
    n=int.from_bytes(nb,'big')
    t,l,p=tl(p); e=int.from_bytes(d[p:p+l],'big')
    return n,e

def find_rsa(kern):
    import numpy as np
    K=np.frombuffer(kern,np.uint8); n=len(K); L=270; omax=n-L
    pre=np.array([0x30,0x82,0x01,0x0A,0x02,0x82,0x01,0x01,0x00],np.uint8)
    suf=np.array([0x02,0x03,0x01,0x00,0x01],np.uint8)
    dk=np.empty((omax,14),np.uint8)
    for j in range(9): dk[:,j]=K[j:j+omax]^pre[j]
    for j in range(5): dk[:,9+j]=K[265+j:265+j+omax]^suf[j]
    wmax=n-14
    def pk8(a):
        v=np.zeros(a.shape[0],np.uint64)
        for j in range(8): v=(v<<np.uint64(8))|a[:,j].astype(np.uint64)
        return v
    dk8=pk8(dk)
    Wf=np.empty((wmax,8),np.uint8)
    for j in range(8): Wf[:,j]=K[j:j+wmax]
    w8=pk8(Wf); order=np.argsort(w8,kind='stable'); w8s=w8[order]
    idx=np.clip(np.searchsorted(w8s,dk8),0,len(w8s)-1)
    for o in np.nonzero(w8s[idx]==dk8)[0]:
        v=dk8[o]; lo=np.searchsorted(w8s,v,'left'); hi=np.searchsorted(w8s,v,'right')
        for w in order[lo:hi]:
            w=int(w)
            if w+32>n or not np.array_equal(K[w:w+14],dk[o]): continue
            key=bytes(K[w:w+32]); enc=bytes(K[int(o):int(o)+L])
            dec=bytes(enc[i]^key[i&0x1f] for i in range(L))
            try: nn,ee=parse_der(dec)
            except: continue
            if ee==65537 and 2040<=nn.bit_length()<=2048:
                return int(o),w,key,nn,ee,dec
    return None

def rsa_open(sig,n,e):
    m=pow(int.from_bytes(sig,'big'),e,n).to_bytes(256,'big')
    assert m[0]==0 and m[1]==1 and all(b==0xFF for b in m[2:0x9F]) and m[0x9F]==0
    return m[0xA0:0xC0], m[0xE0:0x100]   # sha256_in_sig, rc4_key

def fort_rc4(key,ct,variant):
    S=list(range(256)); k=list(key); kl=len(k); j=0
    for i in range(256): j=(j+S[i]+k[i%kl])&0xFF; S[i],S[j]=S[j],S[i]
    i=0
    if variant=='FGT': j=0
    out=bytearray(len(ct))
    for z in range(len(ct)):
        i=(i+1)&0xFF; Si=S[i]; j=(j+Si)&0xFF; Sj=S[j]; S[i],S[j]=Sj,Si
        t1=(Si+Sj)&0xFF
        i1=((i<<5)^(j>>3))&0xFF; i2=((j<<5)^(i>>3))&0xFF
        mix=((S[i2]+S[i1])^0xAA)&0xFF
        out[z]=ct[z]^((S[t1]+S[mix])&0xFF ^ S[(Sj+j)&0xFF])
    return bytes(out)

if __name__=="__main__":
    out=sys.argv[1]; variant=sys.argv[2] if len(sys.argv)>2 else ("FGT" if "FGT" in out else "FFW")
    od="out_"+os.path.basename(out).split(".")[0]; os.makedirs(od,exist_ok=True)
    print("[1] outer decrypt"); ct=load(out); key=find_key(ct)
    print("    outer key:",key.decode()); decrypt_all(ct,key,od+"/decrypted.bin")
    print("[2] ext3 extract"); 
    for f in("flatkc","rootfs.gz","datafs.tar.gz"): ext3_dump(od+"/decrypted.bin",f,od+"/"+f)
    print("[3] locate RSA + decrypt rootfs")
    kern=kernel_raw(open(od+"/flatkc","rb").read())
    o,w,xk,n,e,der=find_rsa(kern); open(od+"/rsa_pub.der","wb").write(der)
    print("    enc@0x%x xorkey@0x%x e=%d bits=%d"%(o,w,e,n.bit_length()))
    rf=open(od+"/rootfs.gz","rb").read(); body,sig=rf[:-256],rf[-256:]
    sh,rc4=rsa_open(sig,n,e); assert hashlib.sha256(body).digest()==sh,"sha mismatch"
    print("    rc4 key:",rc4.hex(),"(sha verified)")
    dec=fort_rc4(rc4,body,variant); assert dec[:2]==b'\x1f\x8b'
    open(od+"/rootfs.decrypted.gz","wb").write(dec); print("[4] wrote",od+"/rootfs.decrypted.gz")
