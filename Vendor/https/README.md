# HTTPS for legacy iOS

The universal static libraries in this directory target armv7 (iOS 6.0,
SDK 6.1) and arm64 (iOS 7.0, SDK 7.1). MintAI uses the bundled Mozilla
root store, not the certificates installed on the device. Refresh it when
shipping updates. Do not add a fallback that ignores trust failures.

The curl license and the Mbed TLS license (Apache 2.0 option) are in
`Resources`. The build enables pthread support and uses the Mbed TLS
alternate clock hook with mach_absolute_time on iOS.

## Rebuild on Linux

Set THEOS and set PROJECT to the absolute path of the MintAI source tree.
Run in a fresh build directory.

```bash
set -e
curl -fSLO https://curl.se/download/curl-8.24.0.tar.xz
curl -fSLO https://github.com/Mbed-TLS/mbedtls/releases/download/mbedtls-3.6.8/mbedtls-3.6.8.tar.bz2
curl -fSLO https://curl.se/ca/cacert-2026-12-03.pem
mv cacert-2026-12-03.pem cacert.pem
sha256sum -c <<'HASHES'
fc2186817a3966cc99567da5d7284bcd5ed0538d654a634f666ebeeeebe4b174  curl-8.24.0.tar.xz
bc54b818e87f49c0b3281dd85d24adaede0e63b4e822e3fbd49c005a38b9595b  mbedtls-3.6.8.tar.bz2
e356a5219f234da64b8589947e3a6f1ed9fc0906358c8d354d804bf3c0ff2f12  cacert.pem
HASHES
tar xf curl-8.24.0.tar.xz
tar xf mbedtls-3.6.8.tar.bz2
for arch in armv7 arm64 host; do
  bash "$PROJECT/Tools/build_https.sh" "$arch"
done
for lib in curl mbedtls mbedx509 mbedcrypto; do
  "$THEOS/toolchain/linux/iphone/bin/lipo" -create "armv7/lib/lib$lib.a" "arm64/lib/lib$lib.a" -output "$PROJECT/Vendor/https/lib$lib.a"
done
cp curl-8.24.0/include/curl/*.h "$PROJECT/Vendor/https/curl/"
cp cacert.pem "$PROJECT/Resources/"
gcc -O2 -Icurl-8.24.0/include "$PROJECT/Tools/https_test.c" -o tls_test -Lhost/lib -lcurl -lmbedtls -lmbedx509 -lmbedcrypto -pthread
python3 "$PROJECT/Tools/test_https.py"
```

The local tests exercise the common HTTPS options on Linux. They do not
run the Objective-C application or use a provider account.
