"""
Copy a module's standard notebooks to notebooks/, to edit them there. The
copies belong to the project: commit them, and `gwf run` runs them in place.

usage: python tools/copy_notebooks.py MODULE [ANALYSIS]
       (or: pixi run copy-notebooks MODULE [ANALYSIS])

  MODULE     its key in analyses.yml
  ANALYSIS   the name of one of its analyses (not needed if there is one)

All the module's notebooks (nb01_*.ipynb, nb02_*.ipynb, ...) are copied, as
later ones may read files the earlier ones write. They get the next free
numbers, in the same order, and an entry each under `notebooks` in
analyses.yml, so that they read what the originals do.
"""

import importlib.util
import json
import re
import sys
from pathlib import Path

import yaml

ROOT = Path(__file__).resolve().parents[1]
PARAMS = re.compile(r"^PARAMS = .*$", re.M)


def helpers():
    spec = importlib.util.spec_from_file_location("_copy_gwfmodule", ROOT / "_gwfmodule.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def add_entries(text, entries):
    """
    analyses.yml with `entries` ({notebook: like}) added to its `notebooks`
    section, leaving the rest, comments too, as it is.
    """
    new = [f"  {name}: {{like: {like}}}" for name, like in entries.items()]
    lines = text.rstrip("\n").split("\n")
    at = next((i for i, line in enumerate(lines) if re.match(r"notebooks\s*:", line)), None)
    if at is None:
        lines += ["", "# The project's own notebooks, run in place in name order, and what they read",
                  "notebooks:", *new]
    else:
        lines[at] = re.sub(r":\s*(\{\s*\}|null|~)", ":", lines[at], count=1)
        last = at
        for i in range(at + 1, len(lines)):
            if re.match(r"\s+[^\s#]", lines[i]):
                last = i
            elif lines[i].strip() and not lines[i].lstrip().startswith("#"):
                break
        lines[last + 1:last + 1] = new
    result = "\n".join(lines) + "\n"

    expected = yaml.safe_load(text) or {}
    expected["notebooks"] = {**(expected.get("notebooks") or {}),
                             **{name: {"like": like} for name, like in entries.items()}}
    try:
        ok = yaml.safe_load(result) == expected
    except yaml.YAMLError:
        ok = False
    if not ok:
        sys.exit("error: could not add the notebooks to analyses.yml by itself; add this "
                 "and copy again:\n\nnotebooks:\n" + "\n".join(new))
    return result


def main(args):
    if not args or len(args) > 2 or args[0] in ("-h", "--help"):
        print(__doc__.strip())
        return 0 if args and args[0] in ("-h", "--help") else 2
    gm = helpers()
    path = ROOT / "analyses.yml"
    text = path.read_text()
    config = yaml.safe_load(text) or {}
    key, modules = args[0], config.get("modules") or {}
    if key not in modules:
        sys.exit(f"error: no module {key} in analyses.yml (there are: {', '.join(modules)})")
    names = [a["name"] for a in modules[key].get("analyses") or []]
    if len(args) == 2:
        analysis = args[1]
    elif len(names) == 1:
        analysis = names[0]
    else:
        sys.exit(f"error: say which analysis of {key}: {', '.join(names)}")
    if analysis not in names:
        sys.exit(f"error: {key} has no analysis {analysis} (there are: {', '.join(names)})")

    source = ROOT / modules[key]["path"] / "notebooks"
    standard = gm.find_notebooks(source) if source != ROOT / "notebooks" else []
    if not standard:
        sys.exit(f"error: {key} has no standard notebooks (nb01_*.ipynb) in {source}")
    like = [f"{key}/{analysis}/{n.removesuffix('.ipynb')}" for n in standard]
    for name, entry in (config.get("notebooks") or {}).items():
        if (entry or {}).get("like") in like:
            sys.exit(f"error: copied already: {name} is like {entry['like']}")

    folder = ROOT / "notebooks"
    folder.mkdir(exist_ok=True)
    first = max([int(n[2:4]) for n in gm.find_notebooks(folder)], default=0) + 1
    if first + len(standard) > 100:
        sys.exit("error: the numbers end at nb99")
    label = re.sub(r"[^A-Za-z0-9_.-]", "_", key if len(names) == 1 else f"{key}_{analysis}")
    copies, entries = {}, {}
    for number, (original, ref) in enumerate(zip(standard, like, strict=True), first):
        name = f"nb{number:02d}_{label}_{original[5:]}"
        notebook = json.loads((source / original).read_text())
        params = f'PARAMS = "steps/notebooks/{name.removesuffix(".ipynb")}.json"'
        replaced = 0
        for cell in notebook["cells"]:
            if cell["cell_type"] == "code":
                code, n = PARAMS.subn(params, "".join(cell["source"]))
                cell.update(source=code.splitlines(True), outputs=[], execution_count=None)
                replaced += n
        if replaced != 1:
            print(f"warning: {original} has {replaced} lines `PARAMS = ...`, not one: check "
                  f"that the copy reads {params.split(' = ')[1]}", file=sys.stderr)
        copies[name] = json.dumps(notebook, indent=1, ensure_ascii=False) + "\n"
        entries[name] = ref

    updated = add_entries(text, entries)
    for name, content in copies.items():
        (folder / name).write_text(content)
        print(f"notebooks/{name}  (like {entries[name]})")
    path.write_text(updated)
    chapters = "\n".join(f"        - notebooks/{name}" for name in copies)
    print(f"""
Added to `notebooks` in analyses.yml. Next:
  1. Edit the copies; packages they need: pixi add NAME
  2. For the site, add them to the chapters in _quarto.yml:
{chapters}
  3. git add analyses.yml _quarto.yml notebooks && git commit
  4. pixi run gwf run, and commit the notebooks again with their outputs""")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
