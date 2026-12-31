#!/usr/bin/env bash
# Render a project from the template (HEAD, so commit first) with slides and
# thesis, and test it: install, lint, tests, a module added with
# add-module (a demo module rendered from munch-group-tool) and used in
# analyses.yml, release-check, the site, and the release scripts.
#
# usage: tools/render-test.sh [output-folder]   (default _render)
#   MUNCH_GROUP_TOOL: munch-group-tool to render the demo module from (a
#   local checkout or a git URL; default: GitHub)
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
template=$(pwd)
out=$(realpath -m "${1:-_render}")
copier=${COPIER:-copier>=9.4,<10}
tool=${MUNCH_GROUP_TOOL:-https://github.com/munch-group/munch-group-tool.git}
git_() { git -c user.name=ci -c user.email=ci@example.com -c protocol.file.allow=always "$@"; }
fail() { echo "render-test: $*" >&2; exit 1; }

rm -rf "$out"
mkdir -p "$out"

echo "== demo module (from munch-group-tool)"
pixi exec --spec "$copier" copier copy --defaults --trust --vcs-ref HEAD \
  --data author_name="Test Author" --data author_email=test@example.com \
  "$tool" "$out/demo-module" >/dev/null
# its lock files, which running it needs
(cd "$out/demo-module" && { pixi install --all & default=$!
  pixi install --manifest-path notebooks/pixi.toml; wait "$default"; })
(cd "$out/demo-module" && git_ init -q -b main && git_ add -A && git_ commit -qm "Create" && git_ tag v0.1.0)

echo "== project"
pixi exec --spec "$copier" copier copy --defaults --vcs-ref HEAD \
  --data author_name="Test Author" --data author_email=test@example.com \
  --data description="Test project" --data slides=true --data thesis=true \
  "$template" "$out/demo-project"
cd "$out/demo-project"
git_ init -q -b main
pixi install
git_ add -A && git_ commit -qm "Create from template"
pixi run lint
pixi run test

echo "== add a module"
git_ config user.name ci; git_ config user.email ci@example.com
pixi run add-module demo-module --from "$out/demo-module"
[ "$(git -C modules/demo-module describe --tags)" = v0.1.0 ] || fail "add-module did not check out the newest release"
grep -q "url = https://github.com/munch-group/demo-module.git" .gitmodules || fail ".gitmodules does not record the GitHub URL"
mkdir -p data && cp modules/demo-module/data/example.fa data/
printf 'ID\tsex\na\tF\nb\tM\n' > data/samples.tsv
cat > analyses.yml <<'YAML'
account:
modules:
  gc:
    path: modules/demo-module
    analyses:
      - {name: genome, fasta: data/example.fa}
sample_table: {path: data/samples.tsv, columns: {sample: ID}}
notebooks: {}  # a comment
YAML
pixi run test
git_ add -A && git_ commit -qm "Add demo-module"
pixi run release-check
test -z "$(git status --porcelain)" || { git status; fail "the checks made the project dirty"; }

echo "== notebooks in the workflow"
pixi run python -m pytest -q "$template/tools/test_notebooks.py"
pixi run copy-notebooks gc
if pixi run copy-notebooks gc 2>/dev/null; then fail "copied the same notebooks twice"; fi
# The first notebook writes a file that the second, the project's own, reads.
pixi run python - <<'PY'
import json
from pathlib import Path
first = Path("notebooks/nb01_gc_summary.ipynb")
nb = json.loads(first.read_text())
def add(nb, i, source):
    nb["cells"].append({"cell_type": "code", "id": i, "metadata": {}, "outputs": [],
                        "execution_count": None, "source": source.splitlines(True)})
add(nb, "w", "pd.read_csv(inputs['summary'], sep='\\t').to_csv(files / 'table.tsv', sep='\\t')")
first.write_text(json.dumps(nb, indent=1))
start = "".join(nb["cells"][1]["source"]).replace("nb01_gc_summary", "nb02_mine")
nb["cells"] = nb["cells"][:1]
add(nb, "p", start)
add(nb, "r", "print('rows', len((files / 'table.tsv').read_text().split('\\n')) - 2, config['cutoff'])")
Path("notebooks/nb02_mine.ipynb").write_text(json.dumps(nb, indent=1))
yml = Path("analyses.yml")
yml.write_text(yml.read_text() + "  nb02_mine.ipynb: {files: steps/notebooks/gc_genome, settings: {cutoff: 0.5}}\n")
PY
git_ add -A && git_ commit -qm "Add notebooks"
mkdir -p .gwf && cp modules/demo-module/tools/smoke-run.sh .gwf/   # .gwf is ignored
run_gwf() { pixi run bash .gwf/smoke-run.sh 300 > .gwf/run.log 2>&1 || { cat .gwf/run.log; fail "gwf run"; }; }
ran() { stat -c %Y.%y "steps/notebooks/$1.done"; }
run_gwf
grep -q "chromosomes: [0-9]*: seq1" notebooks/nb01_gc_summary.ipynb || fail "the notebook was not run in place"
grep -q "sample_table: 2 samples" notebooks/nb01_gc_summary.ipynb || fail "the notebook did not get the sample table"
grep -q 'rows [1-9][0-9]* 0.5' notebooks/nb02_mine.ipynb || fail "the second notebook did not read the first one's file"
[ -n "$(git status --porcelain)" ] || fail "no new outputs to commit"
one=$(ran nb01_gc_summary) two=$(ran nb02_mine)
run_gwf   # not refused, although the outputs are not committed
[ "$one$two" = "$(ran nb01_gc_summary)$(ran nb02_mine)" ] || fail "notebooks ran again for no reason"
edit() { sed -i "s/$2/$3/" "notebooks/$1.ipynb"; }
edit nb02_mine "print('rows'" "print('lines and rows'"
if pixi run bash .gwf/smoke-run.sh 300 > .gwf/run.log 2>&1; then fail "an uncommitted edit was not refused"; fi
grep -q "uncommitted changes" .gwf/run.log || fail "refused for another reason than the edit"
git_ commit -qam "Edit the second"
run_gwf
[ "$one" = "$(ran nb01_gc_summary)" ] || fail "editing the second notebook reran the first"
[ "$two" != "$(ran nb02_mine)" ] || fail "editing the second notebook did not rerun it"
two=$(ran nb02_mine)
edit nb01_gc_summary '\[:30\]' '[:1]'   # chromosomes to show
git_ commit -qam "Edit the first"
run_gwf
[ "$one" != "$(ran nb01_gc_summary)" ] || fail "editing the first notebook did not rerun it"
[ "$two" != "$(ran nb02_mine)" ] || fail "editing the first notebook did not rerun the second"
git_ commit -qam "New outputs"

echo "== site"
pixi run graph
grep -q '"gc/notebooks" \[label="notebooks"\]' _workflow.qmd && grep -q '"gc/summary" -> "notebooks/nb01_gc_summary"' _workflow.qmd \
  || { cat _workflow.qmd; fail "the graph does not show the workflow"; }
git_ add _workflow.qmd && git_ commit -qm "Draw the workflow"
pixi run docs
for f in _book/index.html _book/notebooks/example.html _book/slides/index.html _book/thesis/index.html; do
  [ -f "$f" ] || fail "$f was not rendered"
done
grep -q "<title>gc/summary</title>" _book/index.html || fail "the front page does not show the graph"
test -z "$(git status --porcelain)" || { git status; git diff; fail "rendering the site made the project dirty"; }
grep -q "actions/deploy-pages" .github/workflows/quarto-publish.yml || fail "the site is not deployed from Actions"

echo "== release scripts"
bash tools/release.sh --help | grep -q "usage: tools/release.sh"
published=$(bash tools/publish-release.sh "$(sed -n 's/^version *= *"\([^"]*\)".*/\1/p' pixi.toml | head -1)" --dry-run)
[[ "$published" == *"not released yet"* ]] || fail "publish-release.sh would release a new project: $published"
for f in .github/workflows/*.yml; do pixi run python -c "import sys, yaml; yaml.safe_load(open(sys.argv[1]))" "$f"; done
bash -n tools/git-commit.sh

echo "== a project without slides and thesis"
pixi exec --spec "$copier" copier copy --defaults --vcs-ref HEAD \
  --data author_name="Test Author" --data author_email=test@example.com \
  "$template" "$out/plain" >/dev/null
for d in slides thesis filters; do [ ! -e "$out/plain/$d" ] || fail "$d/ made without being asked for"; done
grep -q "post-render" "$out/plain/_quarto.yml" && fail "post-render without slides or thesis"

echo "render-test: all checks passed"
