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
pixi exec --spec "copier>=9.4,<10" copier copy --trust gh:munch-group/munch-group-project my-project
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
or a fork), an earlier parent project, or any analysis repository. Work on
a branch; everything below is in git, so nothing is lost.

**1. Copy the template over the project.** Copier asks before overwriting
each file only when it has a terminal; this route works with or without
one: overwrite everything, then take back from git what the project keeps.

```bash
git switch -c project-template
pixi exec --spec "copier>=9.4,<10" copier copy --trust --overwrite --vcs-ref vX.Y.Z \
  -d project_name=NAME -d description="..." -d author_name="..." -d author_email=... \
  -d slides=false -d thesis=false \
  gh:munch-group/munch-group-project .
git checkout HEAD -- analyses.yml README.md     # the project's own
```

Give the template as `gh:munch-group/munch-group-project`, so that
`.copier-answers.yml` records where updates come from. In a walls box, map
that URL to a local checkout (see "Updating projects"); if the release tag
is not in the checkout, use `--vcs-ref HEAD` (on the release commit) and
then set `_commit: vX.Y.Z` in `.copier-answers.yml` by hand.

**2. Sort the files.** `git status` and `git diff HEAD` show what copier
changed.

| Take the template's | Keep the project's | Merge by hand |
|:---|:---|:---|
| `workflow.py`, `_gwfmodule.py`, `.gwfconf.json`, `tools/`, `.github/workflows/`, `ruff.toml`, `test/test_workflow.py` | `analyses.yml`, `README.md` (then add the template's Daily routines), the project's notebooks, data, results, `*_workflow.py`, scripts, `references.bib`, slides and thesis content | `pixi.toml`, `_quarto.yml`, `.gitignore`, `.gitattributes`, `CLAUDE.md` |

- `pixi.toml`: the template's header, tasks and packages plus all of the
  project's packages, channels and environments (a `tool` feature for
  project-specific steps), with `version = "0.0.0"`. Keep the project's
  Python if its packages need it (the template pins 3.13), and drop
  `osx-arm64` from `platforms` if R or bioconda packages do not solve
  there. Old tags stay; the first release from the template continues
  from them.
- `_quarto.yml`: list the project's notebooks under `chapters` (only
  chapters are rendered), and remove chapters whose files are gone.
- `.gitignore`: the template's, plus the project's own lines (large data
  files!).
- `.gitattributes`: the template's plus the project's (git-lfs rules).
- `CLAUDE.md`: the project's facts, with the template's rules and layout.
- `notebooks/example.ipynb`, `data/README.md`, `index.qmd`, `LICENSE`:
  delete or adapt; a private analysis repository may not want the
  licence.
- If the workflow needs files that are not in git to be *defined* (an
  index of a large reference), `pixi run test` cannot define it in CI:
  make `test/test_workflow.py` skip when they are missing, and test the
  definition with stand-ins elsewhere.

**3. Remove what the template replaced:** `scripts/rename.py`,
`scripts/git-commit.sh`, `scripts/docs-run-notebooks.sh`, `global_params.*`
(move such values into the notebooks or `analyses.yml`),
`claude-gwf-ref.md`, `.devcontainer/`, `binder/`, `requirements.txt`,
example reports and pages from the old template, the `init` task. Move
analysis code into modules (an existing munch-group module, a new one from
munch-group-tool, or a `<name>_workflow.py` at the root listed with
`path: .`). A project that was already a parent project (relate1Kgenomes,
baboon-itrails) has little to remove.

**4. Check and commit:** `pixi install` (can take 10–15 minutes),
`pixi run lint`, `pixi run test`, `pixi run docs`, then commit, including
`.copier-answers.yml`.

- Lint is part of CI and `release-check` in projects. Fix what is safe
  (imports, unused variables, `zip(strict=False)` keeps behaviour); for old
  notebooks nobody will touch again, exclude them in the project's own
  `lint` task (`pixi.toml` belongs to the project, `ruff.toml` to the
  template): `lint = { cmd = "ruff check . --extend-exclude notebooks/old" }`.
- Submodules in a walls box: initialise them from local checkouts with
  `git -c protocol.file.allow=always -c submodule.modules/NAME.url=/path/to/NAME submodule update --init modules/NAME`
  (`-c`, not `git config`, which in a worktree writes the main checkout's
  config).
- A private repository does not deploy its site (the "Render and Publish"
  jobs skip); the `gh-pages` branch of a public one can be deleted once its
  site deploys from Actions.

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
  pixi exec --spec "copier>=9.4,<10" copier update --defaults --trust
```

The same variables make `copier copy gh:munch-group/munch-group-project`
work in a box (the URL must end in `.git` as above).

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
walls push main                    # git push, if no walls box ever ran in this folder
```

`tools/release.sh` writes the new version to `VERSION` and commits it as
"Release vX.Y.Z". Template CI's release job tags it and creates the GitHub
release once the render test and the shared-files check pass. Projects
release the same way, with the version in their `pixi.toml` (`pixi run
release minor`).

## Shared with the other templates

`project/tools/release.sh`, `release-check.sh`, `publish-release.sh`,
`git-commit.sh`, `.github/workflows/template-update.yml`, `ruff.toml`, and
the gwf files `workflow.py`, `_gwfmodule.py`, `.gwfconf.json`,
`tools/run_notebook.py` and `tools/gwf2dot.py` are copies
of munch-group-tool's; change them there and copy them here (Template CI's
`shared-files` job fails until they match).
