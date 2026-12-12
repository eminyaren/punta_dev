#!/usr/bin/env python3
"""Punta OS automated verification and unit test suite."""

import os
import re
import shutil
import subprocess
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SKIP_DIRS = {".git", "obj", "out", "Punta Icons", "iso", "tests"}

failures = []


def ok(msg):
    print(f"  [PASS] {msg}")


def fail(msg):
    print(f"  [FAIL] {msg}")
    failures.append(msg)


def iter_source_files(exts=(".h", ".m", ".c")):
    for dirpath, dirnames, filenames in os.walk(ROOT):
        dirnames[:] = [
            d for d in dirnames
            if d not in SKIP_DIRS and not d.endswith((".app", ".prefPane", ".theme"))
        ]
        for fn in sorted(filenames):
            if fn.endswith(exts):
                yield os.path.join(dirpath, fn)


def test_localization():
    print("\n1. Localization & Alert Coverage")
    tables = {}
    for lang in ("tr.strings", "en.strings"):
        path = os.path.join(ROOT, "OS7Localization", lang)
        if not os.path.exists(path):
            fail(f"Missing localization file: {path}")
            continue
        keys = []
        bad_lines = []
        with open(path, encoding="utf-8") as f:
            for i, line in enumerate(f, 1):
                s = line.strip()
                if not s or s.startswith("/*") or s.startswith("*") or s in ("{", "}"):
                    continue
                m = re.match(r'^"((?:\\.|[^"\\])*)"\s*=\s*"((?:\\.|[^"\\])*)"\s*;$', s)
                if not m:
                    bad_lines.append((i, s))
                else:
                    keys.append(m.group(1))
        if bad_lines:
            fail(f"{lang}: syntax error at line {bad_lines[0][0]}: {bad_lines[0][1]}")
        else:
            ok(f"{lang}: valid syntax ({len(keys)} entries)")
        dups = sorted({k for k in keys if keys.count(k) > 1})
        if dups:
            fail(f"{lang}: duplicate keys: {dups[:5]}")
        else:
            ok(f"{lang}: zero duplicate keys")
        tables[lang] = set(keys)

    used_keys = set()
    unloc_alerts = []
    for p in iter_source_files((".h", ".m")):
        txt = open(p, errors="replace").read()
        for m in re.finditer(r'OS7L\(\s*@"((?:\\.|[^"\\])*)"', txt):
            used_keys.add(m.group(1))
        for m in re.finditer(r"NSRun(?:Informational|Critical)?AlertPanel\s*\([^;]+;", txt):
            if "OS7L(" not in m.group(0):
                line = txt[: m.start()].count("\n") + 1
                unloc_alerts.append(f"{os.path.relpath(p, ROOT)}:{line}")

    for lang, tset in tables.items():
        missing = sorted(used_keys - tset)
        if missing:
            fail(f"{lang}: {len(missing)} missing OS7L keys (e.g. {missing[:3]})")
        else:
            ok(f"{lang}: 0 missing OS7L keys across {len(used_keys)} used keys")

    if unloc_alerts:
        fail(f"Unlocalized NSRunAlertPanel calls: {unloc_alerts[:5]}")
    else:
        ok("0 unlocalized NSRunAlertPanel calls across codebase")


def test_code_hygiene():
    print("\n2. Syntax Balance & Security Hygiene")
    balance_errs = []
    pkexec_hits = []
    for p in iter_source_files((".h", ".m", ".c")):
        rel = os.path.relpath(p, ROOT)
        txt = open(p, errors="replace").read()
        cleaned = re.sub(
            r'//[^\n]*|/\*[\s\S]*?\*/|"(?:\\.|[^"\\])*"|\'(?:\\.|[^\'\\])*\'',
            "",
            txt,
        )
        if cleaned.count("{") != cleaned.count("}") or cleaned.count("(") != cleaned.count(")"):
            balance_errs.append(rel)
        if rel.startswith("OS7") and re.search(r'\bpkexec\b', re.sub(r'//[^\n]*|/\*[\s\S]*?\*/', '', txt)):
            pkexec_hits.append(rel)

    if balance_errs:
        fail(f"Brace/paren imbalance in: {balance_errs}")
    else:
        ok("All .h/.m/.c source files have balanced braces and parens")

    if pkexec_hits:
        fail(f"Deprecated pkexec usage found in native Punta code: {pkexec_hits}")
    else:
        ok("Zero pkexec calls in native Punta apps/panes")


def test_shell_scripts():
    print("\n3. Shell Script Syntax (bash -n)")
    scripts = [
        "iso/build_os7_iso.sh",
        "vm/install_os7.sh",
        "vm/os7-session",
        "vm/os7-dm",
        "sdk/os7build",
    ]
    for rel in scripts:
        p = os.path.join(ROOT, rel)
        if not os.path.exists(p):
            fail(f"Missing script: {rel}")
            continue
        r = subprocess.run(["bash", "-n", p], capture_output=True, text=True)
        if r.returncode != 0:
            fail(f"{rel}: {r.stderr.strip()}")
        else:
            ok(f"{rel}: bash -n OK")


def test_os7wm_syntax():
    print("\n4. Window Manager (os7wm) C Syntax Check")
    gcc = shutil.which("gcc")
    if not gcc:
        print("  [SKIP] gcc not found")
        return
    inc_flags = [f"-I{os.path.join(ROOT, 'os7wm')}"]
    chroot_inc = os.path.join(ROOT, "iso/work/chroot/usr/include")
    if os.path.isdir(os.path.join(chroot_inc, "cairo")):
        inc_flags += [f"-I{chroot_inc}", f"-I{os.path.join(chroot_inc, 'cairo')}"]
    elif os.path.isdir("/usr/include/cairo"):
        inc_flags += ["-I/usr/include/cairo"]
    else:
        print("  [SKIP] cairo headers not found on host or chroot")
        return

    srcs = [os.path.join(ROOT, "os7wm", f) for f in ("main.c", "client.c", "events.c", "render.c")]
    r = subprocess.run([gcc, "-fsyntax-only", "-Wall"] + inc_flags + srcs, capture_output=True, text=True)
    if r.returncode != 0:
        fail(f"os7wm syntax check failed:\n{r.stderr.strip()}")
    elif r.stderr.strip():
        fail(f"os7wm compiler warnings:\n{r.stderr.strip()}")
    else:
        ok("os7wm/*.c: gcc -fsyntax-only -Wall passed with 0 errors, 0 warnings")


def test_security_api_presence():
    print("\n5. OS7Kit Security & Core APIs")
    sec_path = os.path.join(ROOT, "OS7Kit/OS7Security.h")
    if not os.path.exists(sec_path):
        fail("Missing OS7Kit/OS7Security.h")
        return
    txt = open(sec_path).read()
    for sym in ("os7ShellQuote", "os7IsSafeArchiveMember", "os7RuntimeDir", "os7RunPrivileged"):
        if sym in txt:
            ok(f"OS7Security.h exports {sym}")
        else:
            fail(f"OS7Security.h missing {sym}")
    sdk_path = os.path.join(ROOT, "OS7Kit/PuntaSDK.h")
    if os.path.exists(sdk_path):
        stxt = open(sdk_path).read()
        for sym in ("puntaStandardWindow", "puntaStandardMainMenu", "puntaNotify", "puntaRunApp"):
            if sym in stxt:
                ok(f"PuntaSDK.h exports {sym}")
            else:
                fail(f"PuntaSDK.h missing {sym}")
    else:
        fail("Missing OS7Kit/PuntaSDK.h")


def main():
    print("==========================================")
    print("  Punta OS Automated Test Suite")
    print("==========================================")
    test_localization()
    test_code_hygiene()
    test_shell_scripts()
    test_os7wm_syntax()
    test_security_api_presence()

    print("\n==========================================")
    if failures:
        print(f"  FAILED: {len(failures)} check(s) failed.")
        sys.exit(1)
    print("  ALL CHECKS PASSED!")
    sys.exit(0)


if __name__ == "__main__":
    main()
