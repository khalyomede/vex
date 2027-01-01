# Vex

A type-safe programming language. `vexc`, its compiler, is written in OCaml and compiles programs to C. It also runs them directly (`vexc --run`), which is what the playground does in a browser.

## Before proposing or changing something

- Read the matching section of `DECISIONS.md` before proposing a name, an API or a rule. It says what was decided, why, and what was refused. Do not bring back something refused without a new reason.
- The main principle is "no hidden rules": nothing is dropped, converted or chosen without the code saying so.
- `README.md` and `STANDARD_LIBRARY.md` are the documentation, and say how Vex works today: the README explains the language, and the standard library has every function of the built-in types. The roadmap, in the README, says what comes next, one line for each item.
- `spec` has a file for each item of the roadmap. Read it before working on the item: the work starts once its status is `accepted`.
- Try a Vex sample with the compiler before showing it.

## After a change

- **A decision**: add it to the matching section of `DECISIONS.md`, with its date, its reason, and what was refused. When it replaces another one, rewrite that one instead of adding a second.
- **Something users will notice**: add it to `CHANGELOG.md`, under `## [Unreleased]` at the top (create it when it is missing), in the [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) format. New and improved points go under "Added". "Changed" and "Removed" hold what people must adapt in their programs.
- **A finished roadmap item**: remove it from the roadmap, describe it in its own section of the README, with its types and functions in `STANDARD_LIBRARY.md`, and set the status of its spec to `done`.
- **The compiler, its runtime or an example**: rebuild the playground, once the tests pass.
- **The syntax**: change what colors it too, `editors/tree-sitter/grammar.js` and `editors/vscode/syntaxes/vex.tmLanguage.json`, then build the Zed extension. Its build fails when the grammar does not read a program of the tests that compiles.

## Commands

Run them from the root of the repository. The compiler and its tests run in Docker.

Every test. It builds the compiler from `src` first, so the image does not need to be rebuilt:

```bash
docker compose run --rm --entrypoint sh ocaml tests/run.sh
```

Only the tests whose name has "maybe" or "list". `--no-asan` is faster, but does not see a value used after it was freed:

```bash
docker compose run --rm --entrypoint sh ocaml tests/run.sh --no-asan maybe list
```

After changing what programs or messages say on purpose, `--update` rewrites the `.expected` files. Review them with `git diff`:

```bash
docker compose run --rm --entrypoint sh ocaml tests/run.sh --update
```

Rebuild the image, so that `docker compose run --rm ocaml main.vex` uses the current compiler:

```bash
docker compose build --no-cache ocaml
```

Rebuild the playground, `docs/playground/vexc.js`:

```bash
docker compose run --rm playground
```

Test the Tree-sitter grammar, write its `src` again, and build the Zed extension:

```bash
docker compose run --rm zed
```

After changing a file of `examples`, rewrite the playground's list of examples too:

```bash
sh docs/playground/examples.sh
```

## Where things are

- `src/vexc.ml`: the compiler, the interpreter of `--run`, the formatter and the language server.
- `src/runtime`: the C runtime, a file for each subject. `src/build.ml` puts it inside `vexc`.
- `src/library`: the built-in types written in Vex, a file for each one, which `src/build.ml` puts inside `vexc` too. The names a program can import are in `sql_types` and `form_types`, in `src/vexc.ml`.
- `README.md` and `STANDARD_LIBRARY.md`: `src/build.ml` also puts the first paragraph of each built-in's section inside `vexc`, for what an editor shows on hover. A new built-in needs a section in `STANDARD_LIBRARY.md`, or a line in a table of errors: the test `hovers texts` checks it. GitHub only shows the first 512,000 bytes of a file: the test `documentation sizes` fails before that.
- `src/clock.c`: the C that `vexc` itself calls, for a clock OCaml does not have. `src/clock.js` is the same for the playground.
- `src/tls.c`: the same for TLS. It includes `src/runtime/tls.c`, which compiled programs hold too: change this one, and both do the same.
- `src/sqlite.c`: the same for SQLite, with `src/runtime/sqlite.c`.
- `src/timezones.txt`: the clocks of each timezone, made by `tools/timezones.py`, which says how.
- `src/domains.txt`: the variants of `Domain`, made by `tools/domains.py`, which says how.
- `src/playground.ml`: what the playground's page calls.
- `tools/checks`: scripts that run every test in 8 parts at once (`verify.sh`), run the programs of the tests on a Mac (`mac.py`), compare the C written by two versions of `vexc` (`c_of.sh`), run the queries of the tests on a real PostgreSQL (`sql.py`), write the test `sqlite_queries` from the queries that `postgresql.py` runs too (`queries.py`), run `PostgreSqlConnection` on real ones (`postgresql.py`), and break the programs of the tests to count the syntax errors they give (`syntax.py`). The start of each says how to use it.
- `tests`: the start of `tests/run.sh` explains each folder, and what the names of tests mean, like `loop_...`.
- `examples`: programs shown in the README and the playground.
- `editors/vscode`: the VS Code extension.
- `editors/zed`: the Zed extension. `build.sh` says what it builds.
- `editors/tree-sitter`: the grammar that Zed colors code with. `src` is written from `grammar.js`, and committed since editors compile it.
- `spec`: what each item of the roadmap will do, and its open questions.

## Rules

- A program does the same compiled, with `--run` and in the playground: a change in one is made in the others, with a test.
- Compiled programs free everything they allocate. The tests check it.
- `.vex` files are indented with 4 spaces, as `vexc --format` writes them. The samples of the documentation have 2 spaces on purpose.
- The samples of the README and of `STANDARD_LIBRARY.md` compile, and the tests `readme samples` and `standard library samples` check them. `<!-- skip -->` before a sample leaves it out, and `<!-- error -->` marks one that must not compile. A sample may store a `Result` it never reads, to stay short.
- The documentation and the messages are in simple English, with short sentences.
- `main.vex` at the root is a file to try things: never commit it.
