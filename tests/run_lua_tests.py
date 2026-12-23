"""Runs FSRTimer's Lua tests in Lua 5.1 (the game's version) through lupa.

Run: python -I tests/run_lua_tests.py   (needs: pip install lupa)
"""
import os
import sys

from lupa import lua51

here = os.path.dirname(os.path.abspath(__file__))
root = os.path.dirname(here)
lua = lua51.LuaRuntime(unpack_returned_tuples=True)
lua.globals().ROOT = root.replace("\\", "/")
for name in ("wow_mock.lua", "addon_spec.lua"):
    with open(os.path.join(here, name), encoding="utf-8") as f:
        lua.execute(f.read())
sys.exit(1 if lua.globals().TEST_FAILURES else 0)
