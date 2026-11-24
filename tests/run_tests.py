"""Run Chapter Select Plus's offline tests: compile every Lua file with Lua 5.4 (as UE4SS uses), then run
tests/lua/csp_test.lua against the generated steps.tsv with a fake game and a fake core.

    python -m pip install lupa
    python tests/run_tests.py
"""
import pathlib
import sys

from lupa import lua54

ROOT = pathlib.Path(__file__).resolve().parents[1]
SCRIPTS = ROOT / "ChapterSelectPlus" / "Scripts"
TESTS = ROOT / "tests" / "lua"


def main() -> int:
    lua = lua54.LuaRuntime(unpack_returned_tuples=True)
    check = lua.eval("function(src, name) local f, e = load(src, name); return f ~= nil, e end")
    failures = 0
    for script in sorted(SCRIPTS.rglob("*.lua")):
        ok, error = check(script.read_text(encoding="utf-8"), "@" + script.name)
        if not ok:
            print(f"syntax error: {error}")
            failures += 1
    lua.execute(f'package.path = "{SCRIPTS.as_posix()}/?.lua;{TESTS.as_posix()}/?.lua;" .. package.path')
    lua.globals().STEPS_TEXT = (ROOT / "ChapterSelectPlus" / "steps.tsv").read_text(encoding="utf-8")
    try:
        report = lua.execute((TESTS / "csp_test.lua").read_text(encoding="utf-8"))
    except Exception as exc:
        print(f"csp_test.lua: FAILED {exc}")
        return 1
    for line in str(report).splitlines():
        print(line)
        failures += line.startswith("FAIL")
    print("all passed" if failures == 0 else f"{failures} failure(s)")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
