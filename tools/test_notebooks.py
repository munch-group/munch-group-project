"""
Tests of project/tools/run_notebook.py and copy_notebooks.py. render-test.sh
runs them in the environment of a rendered project, in its folder.
"""

import importlib.util
import json
import subprocess
import sys
from pathlib import Path

import pytest
import yaml

TOOLS = Path.cwd() / "tools"


def load(name):
    spec = importlib.util.spec_from_file_location(name, TOOLS / f"{name}.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


runner, copier = load("run_notebook"), load("copy_notebooks")


def make(path, *sources):
    cells = [{"cell_type": "markdown", "id": "t", "metadata": {}, "source": ["Title"]}]
    cells += [{"cell_type": "code", "id": f"c{i}", "metadata": {"tags": ["x"]},
               "source": s.splitlines(True), "execution_count": None, "outputs": []}
              for i, s in enumerate(sources)]
    path.write_text(json.dumps({"cells": cells, "metadata": {"mine": 1}, "nbformat": 4,
                                "nbformat_minor": 5}))


def run(folder, *args, code=None):
    (folder / "p.json").write_text('{"inputs": {}, "config": {}, "files": "files"}')
    code = code or runner.code_hash(runner.read(folder / "nb.ipynb"))
    return subprocess.run([sys.executable, TOOLS / "run_notebook.py", *args, "--code", code,
                           "--params", "p.json", "--output", "out/nb", "nb.ipynb"],
                          cwd=folder, capture_output=True, text=True)


def test_in_place(tmp_path):
    nb = tmp_path / "nb.ipynb"
    make(nb, "import os; print(os.path.basename(os.environ['NOTEBOOK_PARAMS']))")
    result = run(tmp_path, "--in-place")
    assert result.returncode == 0, result.stderr
    first = nb.read_text()
    saved = json.loads(first)
    assert saved["cells"][1]["outputs"][0]["text"] == ["p.json\n"]
    assert saved["metadata"] == {"mine": 1} and saved["cells"][1]["metadata"] == {"tags": ["x"]}
    assert (tmp_path / "out/nb").exists() and (tmp_path / "files").is_dir()
    assert run(tmp_path, "--in-place").returncode == 0
    assert nb.read_text() == first  # nothing new to commit


def test_failure_leaves_the_notebook_alone(tmp_path):
    nb = tmp_path / "nb.ipynb"
    make(nb, "print('before')", "1 / 0")
    before = nb.read_text()
    result = run(tmp_path, "--in-place")
    assert result.returncode != 0 and "ZeroDivisionError" in result.stderr
    assert nb.read_text() == before and not (tmp_path / "out/nb").exists()
    assert "before" in (tmp_path / "out/nb.failed.ipynb").read_text()


def test_other_code_than_gwf_knows_is_not_run(tmp_path):
    make(tmp_path / "nb.ipynb", "open('ran', 'w').close()")
    result = run(tmp_path, "--in-place", code="0" * 12)
    assert result.returncode != 0 and "has changed" in result.stderr
    assert not (tmp_path / "ran").exists()


EDIT = "from pathlib import Path\np = Path('nb.ipynb')\np.write_text(p.read_text().replace({}, {}))"


def test_code_edited_during_the_run_is_kept(tmp_path):
    nb = tmp_path / "nb.ipynb"
    make(nb, EDIT.format("'AA' + 'A'", "'BBB'"), "x = 'AAA'")
    before = nb.read_text()
    # the cell above holds 'AA' + 'A', so only the second cell changes
    result = run(tmp_path, "--in-place")
    assert result.returncode != 0 and "has changed" in result.stderr
    assert nb.read_text() == before.replace("'AAA'", "'BBB'")
    assert not (tmp_path / "out/nb").exists()


def test_text_edited_during_the_run_is_kept(tmp_path):
    nb = tmp_path / "nb.ipynb"
    make(nb, EDIT.format("'Ti' + 'tle'", "'Edited'"), "print(1)")
    assert run(tmp_path, "--in-place").returncode == 0
    saved = json.loads(nb.read_text())
    assert saved["cells"][0]["source"] == ["Edited"]
    assert saved["cells"][2]["outputs"][0]["text"] == ["1\n"]


@pytest.mark.parametrize("text", [
    "modules: {a: 1}\n",
    "notebooks: {}\n#  nb01: x\nmodules: {a: 1}  # note\n",
    "notebooks:\n  nb01_a.ipynb: {}  # mine\n\n  nb02_b.ipynb:\n    inputs: {}\n\n# m\nmodules: {a: 1}\n",
    "modules: {a: 1}\nnotebooks:\n",
])
def test_add_entries(text):
    result = copier.add_entries(text, {"nb07_x.ipynb": "m/a/nb01_x"})
    assert yaml.safe_load(result)["notebooks"]["nb07_x.ipynb"] == {"like": "m/a/nb01_x"}
    for comment in ("# note", "# mine", "# m\n"):
        assert (comment in text) == (comment in result) or comment == "# m\n"


def test_add_entries_gives_up_on_flow_style():
    with pytest.raises(SystemExit, match="add this"):
        copier.add_entries("notebooks: {nb01_a.ipynb: {}}\n", {"nb02_b.ipynb": "m/a/nb01_x"})
