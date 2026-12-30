#!/usr/bin/env bash
# Run from a build directory with THEOS set. No network access during compilation.
set -euo pipefail
arch=$1
root=$PWD
dest=$root/$arch
mkdir -p "$dest/lib" "$dest/include" "$dest/curl"
args=()
if [ "$arch" = host ]; then
  export CC=gcc AR=ar RANLIB=ranlib
else
  case "$arch" in
    armv7) sdk=6.1; min=6.0; host=arm-apple-darwin ;;
    arm64) sdk=7.1; min=7.0; host=aarch64-apple-darwin ;;
    *) exit 2 ;;
  esac
  bin=$THEOS/toolchain/linux/iphone/bin
  export CC="$bin/clang -target $arch-apple-ios$min -isysroot $THEOS/sdks/iPhoneOS$sdk.sdk"
  export AR="$bin/llvm-ar" RANLIB="$bin/llvm-ranlib" NM="$bin/llvm-nm" STRIP="$bin/strip"
  export PKG_CONFIG=false
  args+=("--host=$host" --build=x86_64-pc-linux-gnu)
fi
export CFLAGS="-Os -fvisibility=hidden -fno-common"
if [ ! -f "$dest/lib/libmbedtls.a" ]; then
  cp -aT mbedtls-3.6.8 "$dest/mbed"
  cd "$dest/mbed"
  sed -i -E 's@^//#define (MBEDTLS_THREADING_(C|PTHREAD))$@#define \1@' include/mbedtls/mbedtls_config.h
  grep '^#define MBEDTLS_THREADING' include/mbedtls/mbedtls_config.h
  if [ "$arch" != host ]; then
    echo '#define MBEDTLS_PLATFORM_MS_TIME_ALT' >> include/mbedtls/mbedtls_config.h
  fi
  make -C library -j4
  if [ "$arch" != host ]; then
    # clock_gettime isn't present on iOS 6/7.
    $CC $CFLAGS -Iinclude -x c -c -o ios_clock.o - <<'C'
#include <mach/mach_time.h>
#include <mbedtls/platform_time.h>
mbedtls_ms_time_t mbedtls_ms_time(void) {
    mach_timebase_info_data_t t;
    mach_timebase_info(&t);
    return (mbedtls_ms_time_t)((double)mach_absolute_time() * t.numer / t.denom / 1e6);
}
C
    $AR rcs library/libmbedcrypto.a ios_clock.o
  fi
  cp library/libmbed*.a "$dest/lib/"
  cp -r include/mbedtls include/psa "$dest/include/"
fi
cd "$dest/curl"
if [ ! -f lib/Makefile ]; then
  "$root/curl-8.24.0/configure" "${args[@]}" --prefix="$dest" \
    --enable-static --disable-shared --with-mbedtls="$dest" \
    --disable-dependency-tracking --disable-docs --disable-manual \
    --disable-ftp --disable-file --disable-ldap --disable-ldaps --disable-rtsp \
    --disable-dict --disable-telnet --disable-tftp --disable-pop3 --disable-imap \
    --disable-smtp --disable-gopher --disable-mqtt --disable-ipfs \
    --disable-websockets --disable-cookies \
    --disable-hsts --disable-alt-svc --disable-netrc --disable-proxy --disable-doh \
    --disable-unix-sockets --without-libpsl --without-libidn2 --without-nghttp2 \
    --without-libssh2 --without-brotli --without-zstd --without-zlib \
    --without-ca-bundle --without-ca-path --enable-threaded-resolver
fi
make -C lib -j4
cp lib/.libs/libcurl.a "$dest/lib/"
grep '^#define USE_MBEDTLS' lib/curl_config.h
