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
cat > analyses.yml <<'YAML'
account:
modules:
  gc:
    path: modules/demo-module
    analyses:
      - {name: genome, fasta: data/example.fa}
YAML
pixi run test
git_ add -A && git_ commit -qm "Add demo-module"
pixi run release-check
test -z "$(git status --porcelain)" || { git status; fail "the checks made the project dirty"; }

echo "== site"
pixi run docs
for f in _book/index.html _book/notebooks/example.html _book/slides/index.html _book/thesis/index.html; do
  [ -f "$f" ] || fail "$f was not rendered"
done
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
