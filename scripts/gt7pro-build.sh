#!/bin/sh
# Pre-build sanity wrapper for the GT7 Pro private fork. This script does not compile an APK:
# the iOS/macOS guest components and final signed APK are produced by GitHub Actions macOS-arm64
# runner, with the Linux-side host/APK assembly job completing packaging. It checks the checked-in
# sources, GT7 Pro switch defaults and packaging sanity before the cloud build starts.
set -eu

cd "$(dirname "$0")/.."

: "${ANDROID_HOME:=$HOME/Android/Sdk}"
: "${NDK_VERSION:=29.0.14206865}"

need() { command -v "$1" >/dev/null 2>&1 || { echo "missing $1" >&2; exit 1; }; }

need git
need cmake
need ninja
need go
need java

if [ ! -d "$ANDROID_HOME" ]; then
  echo "ANDROID_HOME=$ANDROID_HOME does not exist" >&2
  exit 1
fi

export ANDROID_NDK="${ANDROID_NDK:-$ANDROID_HOME/ndk/$NDK_VERSION}"
[ -d "$ANDROID_NDK" ] || { echo "missing NDK $NDK_VERSION at $ANDROID_NDK" >&2; exit 1; }

echo "[1/3] ikernel"
scripts/build.sh

echo "[2/3] GPU host"
scripts/build-gpu.sh host || echo "GPU host skipped/failed; see build-gpu.sh log" >&2

echo "[3/3] APK assembly"
scripts/build-apk.sh
scripts/gt7pro-check.sh

echo "gt7pro-build: pre-flight checks complete. Do not compile the APK locally; trigger the GitHub Actions workflow in the private repository."
