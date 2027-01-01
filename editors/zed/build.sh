#!/bin/sh
# Builds the Zed extension: what Zed's "Install Dev Extension" does, without installing Rust.
# From the repository root: docker compose run --rm zed
#
# It writes editors/tree-sitter/src from grammar.js, which is committed, then editors/zed/grammars/vex.wasm
# and editors/zed/extension.wasm, which are not.
set -e

cd /work/editors/tree-sitter
tree-sitter generate --js-runtime native
tree-sitter test --overview-only

# The grammar must read every program that the compiler does: one that it refuses means that the syntax of
# Vex changed, and that grammar.js did not. The programs whose expected result is a message of the compiler
# are left out.
programs=$(mktemp)
find /work/examples /work/src/library -name '*.vex' > "$programs"
for program in /work/tests/programs/*.vex; do
  read -r first < "${program%.vex}.expected" || true
  case $first in
    "${program##*/}":*) ;;
    *) echo "$program" ;;
  esac
done >> "$programs"
if ! tree-sitter parse --quiet --paths "$programs" 2> /dev/null; then
  echo "The grammar does not read these programs, which are right: change editors/tree-sitter/grammar.js."
  exit 1
fi
echo "The grammar reads $(wc -l < "$programs") programs."

# As Zed compiles a grammar: compile_grammar, in crates/extension/src/extension_builder.rs.
mkdir -p /work/editors/zed/grammars
/opt/wasi-sdk/bin/clang -fPIC -shared -Os -Wl,--export=tree_sitter_vex -Wl,--max-memory=4294967296 \
  -o /work/editors/zed/grammars/vex.wasm -I src src/parser.c

cd /work/editors/zed
# A query that names something the grammar does not have would leave every file without colors.
for query in languages/vex/*.scm; do
  tree-sitter query --grammar-path /work/editors/tree-sitter "$query" /work/examples/main.vex > /dev/null
done

cargo build --quiet --locked --release --target wasm32-wasip2 --target-dir /tmp/target
cp /tmp/target/wasm32-wasip2/release/vex.wasm extension.wasm
echo "Built editors/zed/extension.wasm and editors/zed/grammars/vex.wasm."
