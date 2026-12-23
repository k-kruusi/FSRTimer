"""Checks every game API, event, font and frame FSRTimer uses against Blizzard's Forever UI source.

Run: python -I tests/check_api.py <path to a wow-ui-source checkout of the `forever` branch>
(https://github.com/Gethe/wow-ui-source/tree/forever). Exits 1 if anything is missing.
"""
import os
import re
import sys

ADDON_FILES = ("Core.lua", "UI.lua", "Options.lua")
LUA_NAMES = set("""and break do else elseif end false for function if in local nil not or repeat return then
true until while assert error ipairs next pairs pcall print rawget rawset select setmetatable getmetatable
tonumber tostring type unpack math string table""".split())
# Game functions Blizzard's own UI never calls, with where they are known to work.
KNOWN_GOOD = {}


def addon_tokens(root):
    calls, namespaced, events, strings, globals_used, defined = set(), set(), set(), set(), set(), set()
    methods = set()
    for name in ADDON_FILES:
        src = open(os.path.join(root, name), encoding="utf-8").read()
        src = re.sub(r"--[^\n]*", "", src)
        defined |= set(re.findall(r"(?:local\s+function|local)\s+([A-Za-z_]\w*)", src))
        defined |= set(re.findall(r"^function\s+([A-Za-z_]\w*)\s*\(", src, re.M))
        namespaced |= set(re.findall(r"\b(C_\w+\.\w+)", src))
        namespaced |= set(re.findall(r"\b((?:Settings|MinimalSliderWithSteppersMixin|MenuUtil)\.\w+)", src))
        # A local nickname for a namespace, like `local QL = C_QuestLog`, then QL.IsOnQuest(...).
        for alias, target in re.findall(r"^\s*local\s+(\w+)\s*=\s*(C_\w+)\s*$", src, re.M):
            namespaced |= {f"{target}.{fn}" for fn in re.findall(rf"\b{alias}\.(\w+)", src)}
        # Widget methods, like frame:SetBackdrop(...); the addon's own `function X:Name` are skipped.
        own = set(re.findall(r"function\s+\w+:(\w+)", src))
        methods |= set(re.findall(r":(\w+)\s*\(", re.sub(r'"(?:\\.|[^"\\])*"', '""', src))) - own
        events |= set(re.findall(r"Register(?:Unit)?Event\(\"(\w+)\"", src))
        events |= set(re.findall(r"event == \"(\w+)\"", src))
        strings |= set(re.findall(r"\"(GameFont\w+|BackdropTemplate)\"", src))
        strings |= set(re.findall(r"\"(Interface\\\\[^\"]+)\"", src))
        code = re.sub(r'"(?:\\.|[^"\\])*"', '""', src)  # text inside strings is not code
        for m in re.finditer(r"(?<![\w.:])([A-Za-z_]\w*)\s*\(", code):
            calls.add(m.group(1))
        calls |= set(re.findall(r"pcall\(\s*([A-Za-z_]\w*)\s*[,)]", code))  # functions handed to pcall
        globals_used |= set(re.findall(r"(?<![\w.:])(UIParent|TargetFrame|GameTooltip|DEFAULT_CHAT_FRAME|SlashCmdList|Minimap)\b", code))
    calls -= LUA_NAMES | defined | {"CreateFrame"}
    calls.add("CreateFrame")
    events.discard("ADDON_LOADED")
    return sorted(calls), sorted(namespaced), sorted(events), sorted(strings), sorted(globals_used), sorted(methods)


def load_source(ui_root):
    """Returns (all source text, {namespace: set of function names documented for it})."""
    parts, documented = [], {}
    for dirpath, _, files in os.walk(ui_root):
        for f in files:
            if f.endswith((".lua", ".xml")):
                with open(os.path.join(dirpath, f), encoding="utf-8", errors="replace") as fh:
                    text = fh.read()
                parts.append(text)
                # Each documentation file describes one namespace; read its function names from that
                # file only (not its events, fields or arguments).
                ns = re.search(r'Namespace = "(\w+)"', text)
                functions = re.findall(r'Name = "(\w+)",\s*\n\s*Type = "Function"', text)
                if ns:
                    documented.setdefault(ns.group(1), set()).update(functions)
                elif "APIDocumentation" in dirpath:  # global functions, like UnitCreatureType
                    documented.setdefault("", set()).update(functions)
    return "\n".join(parts), documented


def main(argv):
    if len(argv) < 2:
        print(__doc__)
        return 2
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    source, documented = load_source(argv[1])
    calls, namespaced, events, strings, globals_used, methods = addon_tokens(root)
    missing = []

    def check(kind, token, found):
        note = KNOWN_GOOD.get(token)
        if kind == "asset" and token.startswith("Interface\\\\Icons\\\\"):
            note = "a game icon: icons are game art, so the UI source cannot list them"
        status = "ok" if found else ("ok*" if note else "MISSING")
        print(f"{status:8} {kind:9} {token}" + (f"   ({note})" if note and not found else ""))
        if status == "MISSING":
            missing.append(token)

    for c in calls:
        check("function", c, re.search(rf"(?<![\w.:]){re.escape(c)}\s*\(", source) is not None
              or c in documented.get("", ()))
    for n in namespaced:
        ns, fn = n.split(".")
        found = re.search(rf"\b{re.escape(n)}\b", source) is not None or fn in documented.get(ns, ())
        check("api", n, found)
    for m in methods:
        found = re.search(rf":{m}\s*\(", source) is not None or any(m in names for names in documented.values())
        check("method", m, found)
    for e in events:
        check("event", e, f'"{e}"' in source)
    for s in strings:
        needle = s.replace("\\\\", "\\")
        check("asset", s, needle in source or needle.replace("\\", "\\\\") in source)
    for g in globals_used:
        check("global", g, re.search(rf"\b{g}\b", source) is not None)
    print(f"\n{len(missing)} missing" + (": " + ", ".join(missing) if missing else ""))
    return 1 if missing else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
