"""Run the RisaNotes checks on a real Lua 5.1 runtime (WoW's Lua version).

Needs lupa:  python -m pip install lupa   (or point PYTHONPATH at a --target dir)
"""
import pathlib
import sys

from lupa.lua51 import LuaRuntime

ROOT = pathlib.Path(__file__).resolve().parent.parent
ADDON = ROOT / "RisaNotes"
TESTS = ROOT / "tests"

lua = LuaRuntime(unpack_returned_tuples=True)
load = lua.eval("function(src, name) return assert(loadstring(src, '@' .. name)) end")


def chunk(path):
    return load(path.read_text(encoding="utf-8"), path.name)


failed = 0

# 1. Syntax: every file in the TOC, in TOC order, plus the TOC files exist.
toc = (ADDON / "RisaNotes.toc").read_text(encoding="utf-8").splitlines()
files = [line.strip() for line in toc if line.strip() and not line.startswith("#")]
for name in files:
    chunk(ADDON / name)
print(f"syntax ok (Lua 5.1): {', '.join(files)}")

# 2. Logic tests (no WoW API involved).
ns = lua.table()
for name in ("Storage.lua", "State.lua"):
    chunk(ADDON / name)("RisaNotes", ns)
tests = chunk(TESTS / "test_logic.lua")(ns)
suites = [("logic", list(tests.values()))]

# 3. UI smoke test against a stub of the WoW API.
smoke = TESTS / "test_ui.lua"
if smoke.exists():
    lua.globals().STUB_PATH = (TESTS / "wow_stub.lua").as_posix()
    loader = lua.table()
    for index, name in enumerate(files, 1):
        loader[index] = chunk(ADDON / name)
    suites.append(("ui", list(chunk(smoke)(loader).values())))

for suite, cases in suites:
    ok = 0
    for case in cases:
        try:
            case[2]()
            ok += 1
        except Exception as error:  # noqa: BLE001 - report every failing case
            failed += 1
            print(f"FAIL [{suite}] {case[1]}: {error}")
    print(f"{suite}: {ok}/{len(cases)} passed")

sys.exit(1 if failed else 0)
