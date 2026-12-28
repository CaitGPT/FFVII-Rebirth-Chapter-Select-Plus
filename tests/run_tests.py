"""Run Chapter Select Plus's offline tests with Lua 5.4: compile every Lua file, then
  tests/lua/csp_test.lua   the mod's parts, with a fake game and a fake core
  tests/lua/main_test.lua  the whole mod laid out as installed, with the real Story Steps core

    python -m pip install lupa
    python tests/run_tests.py [--core <the Story Steps core's repository>]

Without --core: story_steps in native/build-config.local.json.
"""
import argparse
import json
import pathlib
import shutil
import sys
import tempfile

from lupa import lua54

ROOT = pathlib.Path(__file__).resolve().parents[1]
SCRIPTS = ROOT / "ChapterSelectPlus" / "Scripts"
TESTS = ROOT / "tests" / "lua"


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--core", type=pathlib.Path)
    core = parser.parse_args().core
    if not core:
        core = pathlib.Path(json.loads((ROOT / "native" / "build-config.local.json").read_text())["story_steps"])

    failures = 0

    def run(name: str, **values: str) -> None:
        nonlocal failures
        lua = lua54.LuaRuntime(unpack_returned_tuples=True)
        lua.execute(f'package.path = "{SCRIPTS.as_posix()}/?.lua;{TESTS.as_posix()}/?.lua;" .. package.path')
        for key, value in values.items():
            lua.globals()[key] = value
        try:
            report = str(lua.execute((TESTS / name).read_text(encoding="utf-8")))
        except Exception as exc:  # an error outside a test
            report = f"FAIL {name}: {exc}"
        print(report)
        failures += sum(line.startswith("FAIL") for line in report.splitlines())

    check = lua54.LuaRuntime(unpack_returned_tuples=True).eval(
        "function(src, name) local f, e = load(src, name); return f ~= nil, e end")
    for script in sorted(SCRIPTS.rglob("*.lua")):
        ok, error = check(script.read_text(encoding="utf-8"), "@" + script.name)
        if not ok:
            print(f"FAIL syntax error: {error}")
            failures += 1
    run("csp_test.lua", STEPS_TEXT=(ROOT / "ChapterSelectPlus" / "steps.tsv").read_text(encoding="utf-8"))
    with tempfile.TemporaryDirectory() as folder:
        end = pathlib.Path(folder) / "End"
        shutil.copytree(ROOT / "ChapterSelectPlus", end / "Mods" / "ChapterSelectPlus")
        shutil.copytree(core / "StoryStepsCore", end / "Mods" / "StoryStepsCore")
        pak = end / "Content" / "Paks" / "~mods" / "StoryStepsCore_P.utoc"
        pak.parent.mkdir(parents=True)
        pak.touch()
        run("main_test.lua", END=str(end))
    print("all passed" if failures == 0 else f"{failures} failure(s)")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
