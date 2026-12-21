# munch-group project template

A [Copier](https://copier.readthedocs.io) template for munch-group
analysis projects: the repository a student or postdoc works in. A new
project gets:

- a [gwf](https://gwf.app) workflow made of analysis modules
  (`analyses.yml`; the modules are repositories made from
  [munch-group-tool](https://github.com/munch-group/munch-group-tool), added
  as git submodules at released versions with `pixi run add-module NAME`);
- notebooks for analysing the results, in VS Code with the project's pixi
  environment as kernel;
- a Quarto site of the notebooks (and, if asked for, slides and a thesis),
  deployed to GitHub Pages from Actions;
- the pixi tasks shared by all munch-group templates (`test`, `lint`,
  `format`, `docs`, `notebooks`, `commit`, `release-check`, `release`) and
  the same release procedure;
- CI that checks that the workflow is defined, and a weekly workflow that
  opens a pull request when the template has a new release.

The project files are in [`project/`](project/); `copier.yml` holds the
questions. Everything else in this repository is about the template itself.

## Start a project

On the cluster, in the folder that holds your projects:

```bash
pixi exec copier copy gh:munch-group/munch-group-project my-project
cd my-project
git init -b main
pixi install
pixi run test
git add -A && git commit -m "Create my-project from template"
gh repo create munch-group/my-project --private --source . --push
```

Copier asks for the project name (defaults to the folder name), a
description, your name and email, and whether you want `slides/` and
`thesis/` (both default to no). Then add modules:

```bash
pixi run add-module relate        # the newest release of munch-group/relate
# edit analyses.yml: a section for it (see modules/relate/docs/configuration.qmd)
pixi run install-envs
pixi run test && pixi run gwf status
git commit -m "Add relate"
```

In a walls box, create the repository outside the box (`gh repo create
munch-group/my-project --private`), then inside: `git remote add origin
https://github.com/munch-group/my-project.git`, `walls push --setup
https://github.com/munch-group/my-project.git` and `walls push main`. Add
modules from local checkouts: `pixi run add-module relate --from ../relate`.

Once, on GitHub, if the site should be public: Settings → Pages → Source:
"GitHub Actions" (or `gh api -X POST repos/munch-group/my-project/pages -f
build_type=workflow`). Template updates need the org secret
`TEMPLATE_UPDATE_TOKEN` to be available to the repository.

## Moving an existing project onto the template

For a project made from the old munch-group-project (by "Use this template"
or a fork), or any analysis repository:

1. On a branch, `copier copy --vcs-ref vX.Y.Z gh:munch-group/munch-group-project .`
   in the repository, answering the questions as for a new project. Copier
   asks before overwriting each file that exists: keep the project's own
   (`README.md`, notebooks, `references.bib`, slides, thesis), take the
   template's for `workflow.py`, `_gwfmodule.py`, `.gwfconf.json`, `tools/`,
   `.github/workflows/` and `.gitignore`, and merge `pixi.toml` (the
   project's packages, the template's tasks and `version = "0.0.0"`) and
   `_quarto.yml` by hand.
2. Remove what the template no longer has: `scripts/rename.py`,
   `scripts/git-commit.sh`, `scripts/docs-run-notebooks.sh`,
   `global_params.*` (move such values into the notebooks or
   `analyses.yml`), `claude-gwf-ref.md`, `.devcontainer/`, `binder/`, the
   `init` task. Move analysis code into modules (an existing munch-group
   module, a new one from munch-group-tool, or a `<name>_workflow.py` at the
   root listed with `path: .`).
3. `pixi install`, `pixi run lint`, `pixi run test`, `pixi run docs`;
   commit, including `.copier-answers.yml`, which is what lets template
   updates find the project's template version from then on.

The `gh-pages` branch, if the project has one, can be deleted once the site
deploys from Actions.

## Updating projects

Every project has a "Template update" workflow (shared with the other
munch-group templates) that runs weekly, and when the template has a new
release opens a pull request with `copier update`. Conflicts are left as
markers on that branch. By hand: `pixi exec copier update --defaults`. In a
walls box, which cannot reach GitHub, point the template URL at a local
checkout:

```bash
GIT_CONFIG_COUNT=1 \
  GIT_CONFIG_KEY_0=url.$HOME/path/to/munch-group-project/.git.insteadOf \
  GIT_CONFIG_VALUE_0=https://github.com/munch-group/munch-group-project.git \
  pixi exec copier update --defaults --trust
```

## Testing the template

```bash
MUNCH_GROUP_TOOL=../munch-group-tool tools/render-test.sh   # renders from HEAD: commit first
```

renders a project with slides and thesis, adds a demo module rendered from
munch-group-tool, and runs lint, tests, release-check and the site. Template
CI runs the same on every push and weekly, and checks that the files shared
with munch-group-tool are identical.

## Releasing the template

In your checkout of `main`, with everything committed:

```bash
tools/release.sh minor --dry-run   # show the version it would release
tools/release.sh minor             # or major, patch, an exact version; --pre for an rc
walls push main                    # or git push
```

`tools/release.sh` writes the new version to `VERSION` and commits it as
"Release vX.Y.Z". Template CI's release job tags it and creates the GitHub
release once the render test and the shared-files check pass. Projects
release the same way, with the version in their `pixi.toml` (`pixi run
release minor`).

## Shared with the other templates

`project/tools/release.sh`, `release-check.sh`, `publish-release.sh`,
`git-commit.sh`, `.github/workflows/template-update.yml`, `ruff.toml`, and
the gwf files `workflow.py`, `_gwfmodule.py` and `.gwfconf.json` are copies
of munch-group-tool's; change them there and copy them here (Template CI's
`shared-files` job fails until they match).
