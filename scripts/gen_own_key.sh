#!/bin/sh
# Eigenes RSA-Paar. Nutzung: gen_own_key.sh [verzeichnis]
set -e
D=${1:-.}; cd "$D"
openssl genrsa -out own.key 2048
openssl rsa -in own.key -RSAPublicKey_out -outform DER -out own_pub.der
[ "$(stat -c%s own_pub.der)" = 270 ] || { echo "DER nicht 270 Byte"; exit 1; }
openssl rsa -RSAPublicKey_in -in own_pub.der -modulus -noout > m1
openssl rsa -in own.key -modulus -noout > m2
cmp m1 m2 && rm -f m1 m2
echo "own.key / own_pub.der erzeugt (270 B)"
