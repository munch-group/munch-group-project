# munch-group-project

The munch-group Copier template for analysis projects (a student's or
postdoc's working repository). Everything under `project/` is the template;
`copier.yml`, `README.md` and `tools/` at the top level are for the template
itself. README.md explains creating, adopting, updating, testing
(`tools/render-test.sh`) and releasing (`tools/release.sh`).

Never `git push` branches or tags, and never create releases: Kasper does
that. Give the commands instead.

- A project is a parent project in munch-group-tool's sense: analyses.yml
  lists modules (git submodules in modules/), and `workflow.py`,
  `_gwfmodule.py`, `.gwfconf.json`, `tools/run_notebook.py`, `tools/gwf2dot.py` are munch-group-tool's files, copied
  unchanged. So are the release scripts, `git-commit.sh`, `ruff.toml` and
  `template-update.yml` (see munch-group-tool's CLAUDE.md, "Shared with the
  other munch-group templates"). Change shared files in munch-group-tool
  and copy them here; Template CI's shared-files job compares them with
  munch-group-tool's main.
- Project-only files: `tools/add-module.sh`, `tools/copy_notebooks.py`, `tools/run-notebooks.sh`,
  `test/test_workflow.py`, the Quarto book (`_quarto.yml.jinja`, notebooks),
  and the optional `slides/` and `thesis/` (+ `filters/`), made by the
  copier questions `slides` and `thesis` through their folder names.
- Copier renders only `*.jinja` files, with `[[ ]]`/`[% %]` delimiters;
  other files (slides use `[[...]{.button}]`) are copied as they are.
- `tools/render-test.sh` renders from HEAD: commit before running it.
  Locally set `MUNCH_GROUP_TOOL` to the sibling checkout (it renders a demo
  module from it). `pixi run docs` renders slides with a Python cell, so it
  needs a Jupyter kernel but no network.
- Releases: `VERSION` and `tools/release.sh`, as in munch-group-tool.
  The `v0.x` history before Copier has no tags; the first template release
  is v1.0.0.
