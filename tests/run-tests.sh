#!/bin/sh
# Host-side regression checks for engine logic that doesn't need SDL or game data.
# Usage (from the repository root): ./tests/run-tests.sh
set -eu
TEST_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
SRC="$TEST_DIR/../src"
BUILD=$(mktemp -d "${TMPDIR:-/tmp}/ultimatum-tests.XXXXXX")
trap 'rm -rf "$BUILD"' EXIT HUP INT TERM
CC=${CC:-clang}
CXX=${CXX:-clang++}

"$CC" -std=c11 -I"$SRC" -I"$TEST_DIR/../deps/miniz" \
    "$TEST_DIR/vga_overlay_test.c" "$SRC/u4file.c" \
    "$TEST_DIR/../deps/miniz/miniz.c" -lz -o "$BUILD/vga"
mkdir "$BUILD/vga-zip" "$BUILD/vga-loose"
(cd "$BUILD/vga-zip" && ../vga)
(cd "$BUILD/vga-loose" && ../vga loose)
printf 'vga passed\n'

"$CC" -std=c11 -Wall -Wextra -Werror -I"$SRC" \
    "$SRC/error.c" "$SRC/experience_settings.c" "$SRC/settings.c" \
    "$TEST_DIR/experience_settings_test.c" -o "$BUILD/experience"
"$BUILD/experience"; printf 'experience passed\n'

"$CXX" -std=c++14 -Wall -Wextra -Werror -I"$SRC" \
    "$SRC/topicjournal.cpp" "$TEST_DIR/topicjournal_test.cpp" -o "$BUILD/topics"
"$BUILD/topics"; printf 'topics passed\n'

"$CXX" -std=c++14 -Wall -Wextra -Werror -I"$SRC" \
    "$SRC/topicjournal.cpp" "$SRC/journal_notebook.cpp" \
    "$TEST_DIR/journal_notebook_test.cpp" -o "$BUILD/notebook"
"$BUILD/notebook"; printf 'notebook passed\n'
