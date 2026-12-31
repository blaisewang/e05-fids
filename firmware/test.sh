#!/bin/bash
# Host tests with sanitizers. No badge, SDK or Docker needed.
set -euo pipefail
cd "$(dirname "$0")"
t="$(mktemp -d "${TMPDIR:-/tmp}/fids-tests.XXXXXXXX")"; trap 'rm -rf "$t"' EXIT
flags=(-std=c99 -O2 -g -Wall -Wextra -Werror -fsanitize=address,undefined -fno-sanitize-recover=all)
( cc "${flags[@]}" tests/proto_test.c src/proto.c src/board.c -o "$t/proto" && "$t/proto" ) & a=$!
( cc "${flags[@]}" tests/safety_test.c -o "$t/safety" && "$t/safety" ) & e=$!
( cc "${flags[@]}" tests/fuel_test.c -o "$t/fuel" && "$t/fuel" ) & f=$!
( cc "${flags[@]}" tests/sound_test.c src/han.c -lm -o "$t/sound" && "$t/sound" ) & g=$!
( cc "${flags[@]}" tests/ui_test.c -o "$t/ui" && "$t/ui" ) & b=$!
( cc "${flags[@]}" tests/render.c src/han.c -o "$t/render" && "$t/render" "$t" && \
    cc "${flags[@]}" tests/demo.c src/han.c -o "$t/demo" && "$t/demo" > /dev/null && echo 'PASS: reference frames and the preview render' ) & c=$!
( cc -std=gnu11 -O1 -g -Wall -Werror -Wno-unused-parameter -fsanitize=thread -I tests/mock -I src \
    tests/runtime_test.c src/proto.c src/board.c -o "$t/runtime" && TSAN_OPTIONS=halt_on_error=1 "$t/runtime" ) & d=$!
( cc -std=gnu11 -O1 -g -Wall -Werror -Wno-unused-parameter -fsanitize=address,undefined -I tests/mock -I src \
    tests/speaker_test.c src/sound.c -o "$t/speaker" && "$t/speaker" ) & h=$!
( cc -std=gnu11 -O1 -g -Wall -Werror -Wno-unused-parameter -Wno-pointer-to-int-cast -Wno-clobbered -Wno-unknown-warning-option -fsanitize=address,undefined \
    -I tests/mock/power -I src tests/power_test.c -o "$t/power" && "$t/power" ) & i=$!
s=0; wait $a || s=1; wait $b || s=1; wait $c || s=1; wait $d || s=1; wait $e || s=1; wait $f || s=1; wait $g || s=1; wait $h || s=1; wait $i || s=1; exit $s
