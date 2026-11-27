#!/usr/bin/env bash
# Build one matrix entry of libadalang_tools and pack a relocatable zip.
#
# Required env (normally set from matrix.json by CI):
#   LIBADALANG_TOOLS_VERSION  e.g. 26.0.0
#   RUNNER_IMAGE              e.g. ubuntu-26.04
#   ARCH                      e.g. x86_64
#   GNAT_NATIVE_VERSION       e.g. 15.2.1
#   ALIRE_VERSION             e.g. 2.1.0 (informational in MANIFEST; CI installs it)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

: "${LIBADALANG_TOOLS_VERSION:?set LIBADALANG_TOOLS_VERSION}"
: "${RUNNER_IMAGE:?set RUNNER_IMAGE}"
: "${ARCH:?set ARCH}"
: "${GNAT_NATIVE_VERSION:?set GNAT_NATIVE_VERSION}"

if [[ "$(uname -s)" != "Linux" ]]; then
  echo "error: packaging is intended for Linux CI (got $(uname -s))" >&2
  exit 1
fi

if ! command -v alr >/dev/null; then
  echo "error: alr not on PATH" >&2
  exit 1
fi

PREFIX="$ROOT/prefix"
STAGE="$ROOT/dist/stage"
ASSET_DIR="$ROOT/dist/assets"
ASSET_NAME="libadalang_tools-${LIBADALANG_TOOLS_VERSION}-${RUNNER_IMAGE}-${ARCH}.zip"
ASSET_PATH="$ASSET_DIR/$ASSET_NAME"

rm -rf "$PREFIX" "$STAGE"
mkdir -p "$PREFIX" "$STAGE" "$ASSET_DIR"

echo "==> Matrix entry"
echo "    libadalang_tools=${LIBADALANG_TOOLS_VERSION}"
echo "    runner_image=${RUNNER_IMAGE}"
echo "    arch=${ARCH}"
echo "    gnat_native=${GNAT_NATIVE_VERSION}"
echo "    alire=${ALIRE_VERSION:-"(runner PATH)"}"

echo "==> Toolchain pin: gnat_native=${GNAT_NATIVE_VERSION}"
alr -n toolchain --select "gnat_native=${GNAT_NATIVE_VERSION}" || \
  alr -n toolchain --select gnat_native
alr -n toolchain --select gprbuild

echo "==> Install libadalang_tools=${LIBADALANG_TOOLS_VERSION} into prefix"
alr -n install --prefix="$PREFIX" "libadalang_tools=${LIBADALANG_TOOLS_VERSION}"

if [[ ! -d "$PREFIX/bin" ]]; then
  echo "error: install produced no $PREFIX/bin" >&2
  exit 1
fi

mkdir -p "$PREFIX/lib"
mapfile -t BINS < <(find "$PREFIX/bin" -type f -executable | sort)
if [[ ${#BINS[@]} -eq 0 ]]; then
  echo "error: no executables under $PREFIX/bin" >&2
  exit 1
fi

echo "==> Collect shared libraries referenced by installed binaries"
is_system_lib() {
  case "$1" in
    /lib/*|/lib64/*|/usr/lib/*|/usr/lib64/*|/usr/lib/x86_64-linux-gnu/*|/usr/lib/aarch64-linux-gnu/*)
      return 0
      ;;
    *)
      return 1
      ;;
  esac
}

copy_deps_for() {
  local bin="$1"
  if ! command -v ldd >/dev/null; then
    return 0
  fi
  while IFS= read -r line; do
    local so
    so="$(awk '/=>/ { print $3 }' <<<"$line")"
    [[ -n "$so" && -f "$so" ]] || continue
    if is_system_lib "$so"; then
      continue
    fi
    cp -an "$so" "$PREFIX/lib/"
  done < <(ldd "$bin" 2>/dev/null || true)
}

for bin in "${BINS[@]}"; do
  copy_deps_for "$bin"
  if command -v patchelf >/dev/null; then
    patchelf --set-rpath '$ORIGIN/../lib' "$bin" 2>/dev/null || true
  fi
done

if command -v ldd >/dev/null; then
  shopt -s nullglob
  for so in "$PREFIX/lib"/*.so*; do
    copy_deps_for "$so"
  done
  shopt -u nullglob
fi

cat >"$PREFIX/env.sh" <<EOF
#!/usr/bin/env bash
# Source this file to use the bundled libadalang_tools binaries.
_ROOT="\$(cd "\$(dirname "\${BASH_SOURCE[0]}")" && pwd)"
export PATH="\${_ROOT}/bin:\${PATH}"
if [[ -d "\${_ROOT}/lib" ]]; then
  export LD_LIBRARY_PATH="\${_ROOT}/lib\${LD_LIBRARY_PATH:+:\$LD_LIBRARY_PATH}"
fi
EOF
chmod +x "$PREFIX/env.sh"

cat >"$PREFIX/MANIFEST.txt" <<EOF
libadalang_tools_version=${LIBADALANG_TOOLS_VERSION}
runner_image=${RUNNER_IMAGE}
arch=${ARCH}
gnat_native_version=${GNAT_NATIVE_VERSION}
alire_version=${ALIRE_VERSION:-unknown}
built_at_utc=$(date -u +%Y-%m-%dT%H:%M:%SZ)
host_uname=$(uname -a)
binaries:
$(printf '  %s\n' "${BINS[@]#"$PREFIX/bin/"}")
EOF

cp -a "$PREFIX/." "$STAGE/"

echo "==> Create $ASSET_NAME"
(
  cd "$STAGE"
  zip -qr "$ASSET_PATH" .
)

(
  cd "$ASSET_DIR"
  sha256sum "$ASSET_NAME" >"${ASSET_NAME}.sha256"
)

echo "==> Packed:"
ls -lh "$ASSET_PATH" "${ASSET_PATH}.sha256"
echo "Asset basename: $ASSET_NAME"
