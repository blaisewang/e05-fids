#!/bin/bash
# build.sh        clean release build
# build.sh dev    incremental build for iteration, never use it for flashing
set -euo pipefail
cd "$(dirname "$0")"
sdk="${E05_SDK:-$HOME/e05-deps/e_badge_707_sdk_200}"
tools="${E05_TOOLCHAIN:-$HOME/e05-deps/jieli-linux-toolchains-20260730.1}"
image="${E05_BUILD_IMAGE:-e05-builder:local}"
reference="${E05_REFERENCE:-$PWD/../../e05-rescue-assistant}/firmware"
test -x "$tools/pi32v2/bin/clang" || { echo 'pi32v2 toolchain not found, set E05_TOOLCHAIN' >&2; exit 1; }
test -f "$reference/elf_inspect.py" || { echo 'E05 board support not found, set E05_REFERENCE to a clone of the E05 DevKit, see docs/building.en.md' >&2; exit 1; }
mkdir -p .build
if [ "${1:-}" = dev ]; then dir="$PWD/.build/dev"; else dir="$(mktemp -d "$PWD/.build/release.XXXXXXXX")"; fi
python3 -E prepare.py "$sdk" "$dir"
out="$dir/build-artifacts"
mkdir -p "$out"
rm -f "$out/build-result.json" "$out/compiled-verification.json"
# No network, no device and no vendor post-download step.
docker run --rm --platform linux/amd64 --pull=never --network none --ulimit nofile=65536:65536 \
  -v "$tools:/opt/jieli:ro" -v "$dir/SDK:/sdk" -w /sdk "$image" \
  make -j"${E05_JOBS:-10}" 'LD=/opt/jieli/pi32v2/bin/ld --plugin /opt/jieli/pi32v2/bin/LLVMgold.so' \
  RUN_POST_SCRIPT=true POST_SCRIPT=/tmp/unused-download.sh </dev/null \
  > "$out/build.log" 2>&1 || { grep -nE 'error|undefined' "$out/build.log" | head -40 >&2; exit 1; }
elf="$dir/SDK/cpu/br35/tools/sdk.elf"
python3 -E "$reference/elf_inspect.py" "$elf" "$out" > /dev/null
python3 -E "$reference/verify_compiled.py" "$elf" "$out/compiled-verification.json" > /dev/null
python3 -c "import json,sys; r=json.load(open(sys.argv[1])); print('application', r['app_bytes'], 'of 1113664 bytes, sha256', r['app_sha256'])" "$out/build-result.json"
echo "FIDS_RUN=$dir"
