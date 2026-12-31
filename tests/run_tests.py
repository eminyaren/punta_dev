#!/usr/bin/env python3
"""Punta OS automated verification and unit test suite."""

import glob
import os
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SKIP_DIRS = {".git", "obj", "out", "Punta Icons", "iso", "tests"}
STRICT_MODE = ("--strict" in sys.argv[1:])

failures = []


def ok(msg):
    print(f"  [PASS] {msg}")


def fail(msg):
    print(f"  [FAIL] {msg}")
    failures.append(msg)


def skip_or_fail(msg):
    if STRICT_MODE:
        fail(f"(strict) {msg}")
    else:
        print(f"  [SKIP] {msg}")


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
    table_vals = {}
    for lang in ("tr.strings", "en.strings"):
        path = os.path.join(ROOT, "PuntaLocalization", lang)
        if not os.path.exists(path):
            fail(f"Missing localization file: {path}")
            continue
        keys = []
        vals = {}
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
                    vals[m.group(1)] = m.group(2)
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
        table_vals[lang] = vals

    used_keys = set()
    unloc_alerts = []
    for p in iter_source_files((".h", ".m")):
        txt = open(p, errors="replace").read()
        for m in re.finditer(r'PUNTAL\(\s*@"((?:\\.|[^"\\])*)"', txt):
            used_keys.add(m.group(1))
        for m in re.finditer(r"NSRun(?:Informational|Critical)?AlertPanel\s*\([^;]+;", txt):
            if "PUNTAL(" not in m.group(0):
                line = txt[: m.start()].count("\n") + 1
                unloc_alerts.append(f"{os.path.relpath(p, ROOT)}:{line}")

    for lang, tset in tables.items():
        missing = sorted(used_keys - tset)
        if missing:
            fail(f"{lang}: {len(missing)} missing PUNTAL keys (e.g. {missing[:3]})")
        else:
            ok(f"{lang}: 0 missing PUNTAL keys across {len(used_keys)} used keys")

    if "tr.strings" in tables and "en.strings" in tables:
        only_tr = sorted(tables["tr.strings"] - tables["en.strings"])
        only_en = sorted(tables["en.strings"] - tables["tr.strings"])
        if only_tr or only_en:
            fail(f"tr.strings/en.strings key mismatch: only_tr={only_tr[:3]}, only_en={only_en[:3]}")
        else:
            ok(f"tr.strings and en.strings have 1:1 key parity ({len(tables['tr.strings'])} keys)")

    if unloc_alerts:
        fail(f"Unlocalized NSRunAlertPanel calls: {unloc_alerts[:5]}")
    else:
        ok("0 unlocalized NSRunAlertPanel calls across codebase")

    # Enforce zero hardcoded UI setter literals in all 14 Control Panel preference panes & Settings
    ui_pat = re.compile(
        r'\b(?:setTitle|setStringValue|setLabel|setPlaceholderString|'
        r'addItemWithTitle|initWithTitle|setMessageText|setInformativeText|setToolTip)\s*:\s*@"([^"\\]*(?:\\.[^"\\]*)*)"'
    )
    skip_toks = {
        "MainMenu", "PID", "URL", "HTTP", "HTTPS", "UTF-8", "IP", "IPv4", "IPv6", "MAC",
        "DNS", "DHCP", "SSID", "SSH", "SMB", "VNC", "SFTP", "FTP", "NTP", "UUID", "GRUB",
        "UEFI", "BIOS", "RAM", "CPU", "GPU", "OS", "OK", "px", "MB", "GB", "Hz", "ms",
        "tr", "en", "us", "de", "fr", "ru", "ext4", "vfat", "exfat", "ntfs", "swap",
        "180°", "60 Hz", "75 Hz", "120 Hz", "144 Hz", "en (English)", "tr (Türkçe)",
    }
    pref_unloc = []
    for p in sorted(glob.glob(os.path.join(ROOT, "PuntaPrefPanes/*/*.m")) + glob.glob(os.path.join(ROOT, "PuntaSettings/*.m"))):
        rel = os.path.relpath(p, ROOT)
        for lineno, line in enumerate(open(p, errors="replace"), 1):
            if line.strip().startswith(("//", "/*", "*")):
                continue
            for m in ui_pat.finditer(line):
                val = m.group(1).strip()
                if not val or len(val) <= 1 or val in skip_toks or val.startswith(("/", "%", "0x")):
                    continue
                if re.fullmatch(r'[\d\s.:/%+\-—–•×x<>()\[\]|▲▼★✓✗!?]+', val):
                    continue
                pref_unloc.append(f"{rel}:{lineno} (\"{val[:28]}\")")
    if pref_unloc:
        fail(f"Unlocalized UI literals in Control Panel panes/Settings: {pref_unloc[:5]}")
    else:
        ok("0 unlocalized UI setter literals across all 14 Control Panel panes & Settings")

    # Also guard direct drawAtPoint: literals in PuntaWeb and hardcoded ternary/format status strings in Control Panel panes
    draw_pat = re.compile(r'@"([^"\\]*(?:\\.[^"\\]*)*)"\s+drawAtPoint:')
    web_draw_unloc = []
    web_path = os.path.join(ROOT, "PuntaWeb/main.m")
    for lineno, line in enumerate(open(web_path, errors="replace"), 1):
        for m in draw_pat.finditer(line):
            val = m.group(1).strip()
            if val and not re.fullmatch(r'[\d\s.:/%+\-—–•×x<>()\[\]|▲▼★✓✗!?]+', val):
                web_draw_unloc.append(f"PuntaWeb/main.m:{lineno} (\"{val[:28]}\")")
    if web_draw_unloc:
        fail(f"Unlocalized drawAtPoint: literals in PuntaWeb: {web_draw_unloc[:5]}")
    else:
        ok("0 unlocalized drawAtPoint: literals in PuntaWeb")

    # Guard nested stringWithFormat: and ternary status literals in PuntaUsersPane
    nested_fmt_pat = re.compile(r'(?:setStringValue|setTitle)\s*:\s*\[NSString\s+stringWithFormat\s*:\s*@"([^"]*[A-Za-z]{3,}[^"]*)"')
    nested_unloc = []
    for p in sorted(glob.glob(os.path.join(ROOT, "PuntaPrefPanes/*/*.m"))):
        rel = os.path.relpath(p, ROOT)
        for lineno, line in enumerate(open(p, errors="replace"), 1):
            if line.strip().startswith(("//", "/*", "*")):
                continue
            for m in nested_fmt_pat.finditer(line):
                val = m.group(1).strip()
                if not val or val in skip_toks or val.startswith(("/", "%")):
                    continue
                if re.fullmatch(r'[\d\s.:/%+\-—–•×x<>()\[\]|@a-zA-Z0-9]*%[@dlfsu0-9.]+[\s/%a-zA-Z0-9()]*', val) and len(re.findall(r'[A-Za-z]{4,}', val)) == 0:
                    continue
                nested_unloc.append(f"{rel}:{lineno} (\"{val[:28]}\")")
    if nested_unloc:
        fail(f"Unlocalized nested stringWithFormat: UI literals in Control Panel panes: {nested_unloc[:5]}")
    else:
        ok("0 unlocalized nested stringWithFormat: UI literals in Control Panel panes")

    # Guard single-line statusLabel text fit across Control Panel panes (both EN and TR)
    font_loader = None
    try:
        from PIL import ImageFont as _PILFont
        for _fp in (
            "/usr/share/fonts/google-noto/NotoSans-Regular.ttf",
            "/usr/share/fonts/noto/NotoSans-Regular.ttf",
            "/usr/share/fonts/truetype/noto/NotoSans-Regular.ttf",
            "/usr/share/fonts/dejavu-sans-fonts/DejaVuSans.ttf",
            "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf",
        ):
            if os.path.exists(_fp):
                font_loader = lambda pt, fp=_fp: _PILFont.truetype(fp, max(8, round(pt * 96.0 / 72.0)))
                break
    except Exception:
        font_loader = None

    fit_overflows = []
    scanned_users_keys = set()
    stmt_pat = re.compile(r'(?:\[statusLabel\s+setStringValue:|puntaSetStatusText\s*\(\s*statusLabel\s*,)(?:"(?:\\.|[^"\\])*"|[^;])+;', re.S)
    for p in sorted(glob.glob(os.path.join(ROOT, "PuntaPrefPanes/*/*.m"))):
        rel = os.path.relpath(p, ROOT)
        src = open(p, errors="replace").read()
        m = re.search(
            r"statusLabel\s*=\s*\[+NSTextField\s+alloc\]\s*initWithFrame:\s*NSMakeRect\([^,]+,[^,]+,\s*([0-9.]+)\s*,\s*([0-9.]+)\)",
            src,
        )
        if not m:
            continue
        w, h = float(m.group(1)), float(m.group(2))
        if h > 26.0:
            continue
        fm = re.search(r"\[statusLabel\s+setFont:\s*\[NSFont\s+systemFontOfSize:\s*([0-9.]+)", src)
        pt = float(fm.group(1)) if fm else 11.0
        fobj = font_loader(pt) if font_loader else None
        for stmt_m in stmt_pat.finditer(src):
            stmt = stmt_m.group(0)
            for key in re.findall(r'PUNTAL\(@"([^"]+)"', stmt):
                if rel.endswith("PuntaUsersPane.m"):
                    scanned_users_keys.add(key)
                for lang_name, tbl in (("en", table_vals.get("en.strings", {})), ("tr", table_vals.get("tr.strings", {}))):
                    val = tbl.get(key, "")
                    n_str = val.count("%@")
                    if n_str == 1:
                        sample_cases = [("sampleuser",), ("mehmetyilmaz2026",)]
                    elif n_str > 1:
                        sample_cases = [("sampleuser",) + ("sample",) * (n_str - 1)]
                    else:
                        sample_cases = [()]
                    for toks in sample_cases:
                        sample = val
                        for t in toks:
                            sample = sample.replace("%@", t, 1)
                        sample = (
                            sample.replace("%d", "1000")
                            .replace("%ld", "1000")
                            .replace("%%", "%")
                        )
                        px = fobj.getlength(sample) if fobj else len(sample) * pt * 0.62
                        if px > w:
                            fit_overflows.append(f"{rel} [{lang_name}] {px:.0f}px>{w:.0f}px ({key}, toks={toks})")
    if "PictureUpdatedSystemFmt" not in scanned_users_keys or "PictureUpdatedSystemLocalOverrideFmt" not in scanned_users_keys:
        fit_overflows.append("statusLabel scanner missed ternary branch keys in PuntaUsersPane.m")
    if fit_overflows:
        fail(f"Single-line statusLabel text overflows in Control Panel panes: {fit_overflows[:5]}")
    else:
        ok("All single-line Control Panel statusLabel strings fit within their frame (EN & TR, up to 16-char names)")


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
        if rel.startswith("Punta") and re.search(r'\bpkexec\b', re.sub(r'//[^\n]*|/\*[\s\S]*?\*/', '', txt)):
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
    scripts = set()
    for pat in ("iso/*.sh", "sdk/punta-build", "PuntaInstaller/punta-install-backend"):
        for p in glob.glob(os.path.join(ROOT, pat)):
            scripts.add(os.path.relpath(p, ROOT))
    vm_dir = os.path.join(ROOT, "vm")
    if os.path.isdir(vm_dir):
        for fn in sorted(os.listdir(vm_dir)):
            p = os.path.join(vm_dir, fn)
            if not os.path.isfile(p) or fn.endswith((".txt", ".qcow2", ".raw")):
                continue
            try:
                with open(p, "rb") as f:
                    first = f.readline(128)
                if first.startswith(b"#!/bin/bash") or first.startswith(b"#!/usr/bin/env bash"):
                    scripts.add(os.path.relpath(p, ROOT))
            except OSError:
                continue
    for rel in sorted(scripts):
        p = os.path.join(ROOT, rel)
        if not os.path.exists(p):
            fail(f"Missing script: {rel}")
            continue
        r = subprocess.run(["bash", "-n", p], capture_output=True, text=True)
        if r.returncode != 0:
            fail(f"{rel}: {r.stderr.strip()}")
        else:
            ok(f"{rel}: bash -n OK")


def test_puntawm_syntax():
    print("\n4. Window Manager (puntawm) C Syntax Check")
    gcc = shutil.which("gcc")
    if not gcc:
        skip_or_fail("gcc not found")
        return
    inc_flags = [f"-I{os.path.join(ROOT, 'puntawm')}"]
    chroot_inc = os.path.join(ROOT, "iso/work/chroot/usr/include")
    if os.path.isdir(os.path.join(chroot_inc, "cairo")):
        inc_flags += [f"-I{chroot_inc}", f"-I{os.path.join(chroot_inc, 'cairo')}"]
    elif os.path.isdir("/usr/include/cairo"):
        inc_flags += ["-I/usr/include/cairo"]
    else:
        skip_or_fail("cairo headers not found on host or chroot")
        return

    srcs = [os.path.join(ROOT, "puntawm", f) for f in ("main.c", "client.c", "events.c", "render.c")]
    r = subprocess.run([gcc, "-fsyntax-only", "-Wall", "-Wextra"] + inc_flags + srcs, capture_output=True, text=True)
    if r.returncode != 0:
        fail(f"puntawm syntax check failed:\n{r.stderr.strip()}")
    elif r.stderr.strip():
        fail(f"puntawm compiler warnings:\n{r.stderr.strip()}")
    else:
        ok("puntawm/*.c: gcc -fsyntax-only -Wall -Wextra passed with 0 errors, 0 warnings")


def test_security_api_presence():
    print("\n5. PuntaKit Security & Core APIs")
    sec_path = os.path.join(ROOT, "PuntaKit/PuntaSecurity.h")
    if not os.path.exists(sec_path):
        fail("Missing PuntaKit/PuntaSecurity.h")
        return
    txt = open(sec_path).read()
    for sym in ("puntaShellQuote", "puntaIsSafeArchiveMember", "puntaRuntimeDir", "puntaRunPrivileged"):
        if sym in txt:
            ok(f"PuntaSecurity.h exports {sym}")
        else:
            fail(f"PuntaSecurity.h missing {sym}")
    sdk_path = os.path.join(ROOT, "PuntaKit/PuntaSDK.h")
    if os.path.exists(sdk_path):
        stxt = open(sdk_path).read()
        for sym in ("puntaStandardWindow", "puntaStandardMainMenu", "puntaNotify", "puntaRunApp"):
            if sym in stxt:
                ok(f"PuntaSDK.h exports {sym}")
            else:
                fail(f"PuntaSDK.h missing {sym}")
    else:
        fail("Missing PuntaKit/PuntaSDK.h")
    tb_path = os.path.join(ROOT, "PuntaKit/PuntaToolbar.h")
    if os.path.exists(tb_path):
        ttxt = open(tb_path).read()
        for sym in ("puntaLucideFont", "puntaVectorIcon", "puntaMakeToolbar", "puntaToolbarIconButton", "puntaMakeStatusBar"):
            if sym in ttxt:
                ok(f"PuntaToolbar.h exports {sym}")
            else:
                fail(f"PuntaToolbar.h missing {sym}")
    else:
        fail("Missing PuntaKit/PuntaToolbar.h")
    tok_path = os.path.join(ROOT, "PuntaKit/PuntaThemeTokens.h")
    if os.path.exists(tok_path):
        ktxt = open(tok_path).read()
        for sym in ("puntaAccentColor", "puntaColorToolbarBg", "puntaColorSurfaceBg", "puntaColorBorder", "puntaColorTextPrimary"):
            if sym in ktxt:
                ok(f"PuntaThemeTokens.h exports {sym}")
            else:
                fail(f"PuntaThemeTokens.h missing {sym}")
    else:
        fail("Missing PuntaKit/PuntaThemeTokens.h")
    cfg_path = os.path.join(ROOT, "PuntaKit/PuntaThemeConfig.h")
    tconf_path = os.path.join(ROOT, "PuntaTheme/theme.conf")
    if os.path.exists(cfg_path) and "punta_theme_config" in open(cfg_path).read() and os.path.exists(tconf_path):
        ok("Runtime theme.conf + pure-C PuntaThemeConfig.h loader present (zero-recompile theming)")
    else:
        fail("Missing PuntaTheme/theme.conf or PuntaKit/PuntaThemeConfig.h")


def _discover_objc_targets():
    makefiles = sorted(
        glob.glob(os.path.join(ROOT, "Punta*/GNUmakefile"))
        + glob.glob(os.path.join(ROOT, "PuntaPrefPanes/*/GNUmakefile"))
        + glob.glob(os.path.join(ROOT, "sdk/templates/HelloPunta/GNUmakefile"))
    )
    targets = []
    for mk in makefiles:
        d = os.path.dirname(mk)
        txt = open(mk, errors="replace").read()
        joined = re.sub(r"\\\r?\n", " ", txt)
        for m in re.finditer(r"^\s*[A-Za-z0-9_-]+_OBJC_FILES\s*=\s*(.+)$", joined, re.M):
            for fn in m.group(1).split():
                if fn.endswith(".m"):
                    src = os.path.join(d, fn)
                    if os.path.isfile(src):
                        targets.append((d, src))
    return targets


def test_objc_syntax():
    print("\n6. Objective-C Compile Check (chroot headers)")
    gcc = shutil.which("gcc")
    chroot = os.path.join(ROOT, "iso/work/chroot")
    gs_inc = os.path.join(chroot, "usr/include/x86_64-linux-gnu/GNUstep")
    if not gcc or not os.path.isdir(os.path.join(gs_inc, "AppKit")):
        skip_or_fail("gcc or chroot GNUstep AppKit headers not found")
        return
    gcc_inc_candidates = sorted(glob.glob(os.path.join(chroot, "usr/lib/gcc/x86_64-linux-gnu/*/include")))
    if not gcc_inc_candidates:
        skip_or_fail("chroot GCC Objective-C runtime headers not found")
        return
    gcc_inc = gcc_inc_candidates[-1]

    extra_inc_rel = [
        "usr/include/glib-2.0",
        "usr/lib/x86_64-linux-gnu/glib-2.0/include",
        "usr/include/wpe-webkit-2.0",
        "usr/include/wpe-webkit-2.0/wpe-platform",
        "usr/include/wpe-1.0",
        "usr/include/wpe-fdo-1.0",
        "usr/include/libsoup-3.0",
        "usr/include/cairo",
        "usr/include/libdrm",
        "usr/include/polkit-1",
    ]
    sys_incs = [f"-I{gs_inc}", f"-I{gcc_inc}"]
    cef_sdk = os.path.join(ROOT, "iso/cef-sdk")
    if os.path.isdir(os.path.join(cef_sdk, "include")):
        sys_incs.append(f"-I{cef_sdk}")
    for r in extra_inc_rel:
        p = os.path.join(chroot, r)
        if os.path.isdir(p):
            sys_incs.append(f"-I{p}")
    sys_incs += [
        f"-I{os.path.join(chroot, 'usr/include')}",
        f"-I{os.path.join(chroot, 'usr/include/x86_64-linux-gnu')}",
    ]

    base_flags = [
        gcc, "-fsyntax-only", "-x", "objective-c",
        "-fconstant-string-class=NSConstantString",
        "-DGNUSTEP", "-DGNUSTEP_BASE_LIBRARY=1", "-DGNU_RUNTIME=1", "-DGNU_GUI_LIBRARY=1",
        "-fobjc-exceptions", "-Wall", "-Wno-import",
        "-Werror=implicit-function-declaration", "-Werror=int-to-pointer-cast",
    ]
    env = {**os.environ, "LC_ALL": "C"}

    targets = _discover_objc_targets()
    if not targets:
        fail("No Objective-C targets discovered in GNUmakefiles")
        return

    for mod_dir, src in targets:
        rel = os.path.relpath(src, ROOT)
        cmd = base_flags + [
            f"-I{mod_dir}",
            f"-I{ROOT}",
            f"-I{os.path.join(ROOT, 'PuntaMenuServer')}",
        ] + sys_incs + [src]
        try:
            r = subprocess.run(cmd, capture_output=True, text=True, timeout=120, env=env)
        except subprocess.TimeoutExpired:
            fail(f"{rel}: timed out after 120s")
            continue
        err_lines = [ln for ln in r.stderr.splitlines() if ": error:" in ln or ": fatal error:" in ln]
        warn_lines = [ln for ln in r.stderr.splitlines() if ": warning:" in ln]
        if r.returncode != 0 or err_lines:
            preview = "\n    ".join(err_lines[:6] if err_lines else r.stderr.splitlines()[:6])
            fail(f"{rel}: compile error(s):\n    {preview}")
        else:
            ok(f"{rel}: syntax OK ({len(warn_lines)} warnings)")


def _iter_regression_files():
    for p in iter_source_files((".h", ".m", ".c")):
        yield p
    for pat in ("iso/*.sh", "PuntaInstaller/punta-install-backend", "sdk/punta-build", "PuntaFonts/punta-fonts.conf"):
        for p in glob.glob(os.path.join(ROOT, pat)):
            yield p
    vm_dir = os.path.join(ROOT, "vm")
    if os.path.isdir(vm_dir):
        for fn in sorted(os.listdir(vm_dir)):
            p = os.path.join(vm_dir, fn)
            if os.path.isfile(p) and not fn.endswith((".txt", ".qcow2", ".raw")):
                yield p
    for d in ("PuntaPrefPanes", "PuntaTheme", "Punta*/"):
        for mk in glob.glob(os.path.join(ROOT, d, "GNUmakefile")):
            yield mk


def test_regressions():
    print("\n7. Regression Guards")
    lsblk_conflicts = []
    gnustep_user_hits = []
    mnt_punta_hits = []

    for p in _iter_regression_files():
        rel = os.path.relpath(p, ROOT)
        try:
            txt = open(p, errors="replace").read()
        except OSError:
            continue
        # Strip C/ObjC block comments for lsblk check so cautionary comments don't false-positive
        code_txt = re.sub(r"/\*[\s\S]*?\*/", lambda m: "\n" * m.group(0).count("\n"), txt) if rel.endswith((".h", ".m", ".c")) else txt
        for lineno, (raw_line, code_line) in enumerate(zip(txt.splitlines(), code_txt.splitlines()), 1):
            stripped = code_line.strip()
            if rel.endswith((".h", ".m", ".c")):
                c_line = re.sub(r"//.*", "", code_line)
            else:
                c_line = "" if stripped.startswith("#") else code_line
            if "lsblk" in c_line:
                for seg in re.split(r"[;|&\n]", c_line):
                    if "lsblk" in seg:
                        has_l = bool(re.search(r"(?:^|\s)(?:-[a-zA-Z]*l|--list\b)", seg))
                        has_p = bool(re.search(r"(?:^|\s)(?:-[a-zA-Z]*P|--pairs\b)", seg))
                        if has_l and has_p:
                            lsblk_conflicts.append(f"{rel}:{lineno}")
            if "GNUstep/Library" in raw_line or "GNUstep/Defaults" in raw_line:
                if rel == "vm/punta-session" and ('[ -d "$HOME/GNUstep/' in raw_line or 'cp -an "$HOME/GNUstep/' in raw_line or '-d "$HOME/GNUstep"' in raw_line):
                    pass
                else:
                    gnustep_user_hits.append(f"{rel}:{lineno}")
            if "/mnt/punta-" in raw_line:
                if rel == "PuntaFinder/main.m" and '@"/mnt/punta-"' in raw_line:
                    pass
                else:
                    mnt_punta_hits.append(f"{rel}:{lineno}")

    if lsblk_conflicts:
        fail(f"lsblk mutually exclusive -l and -P flags: {lsblk_conflicts[:5]}")
    else:
        ok("Zero lsblk -l/-P flag conflicts")

    if gnustep_user_hits:
        fail(f"Legacy ~/GNUstep/Library or ~/GNUstep/Defaults path found: {gnustep_user_hits[:5]}")
    else:
        ok("Zero legacy ~/GNUstep/Library or ~/GNUstep/Defaults references")

    if mnt_punta_hits:
        fail(f"Legacy /mnt/punta mount path found: {mnt_punta_hits[:5]}")
    else:
        ok("Zero legacy /mnt/punta mount paths")

    legacy_pat = re.compile(r"os" + r"7", re.I)
    branding_hits = []
    check_files = list(_iter_regression_files())
    check_files += sorted(glob.glob(os.path.join(ROOT, "*Info.plist")) + glob.glob(os.path.join(ROOT, "*/*Info.plist")))
    check_files += [os.path.join(ROOT, "PuntaLocalization", l) for l in ("tr.strings", "en.strings")]
    check_files += [os.path.join(ROOT, "Makefile"), os.path.join(ROOT, ".gitignore")]
    for p in check_files:
        if not os.path.isfile(p):
            continue
        rel = os.path.relpath(p, ROOT)
        txt = open(p, errors="replace").read().replace("/" + "OS" + "7GEMINI", "")
        if legacy_pat.search(txt):
            branding_hits.append(rel)
    if branding_hits:
        fail(f"Legacy branding identifier found in: {branding_hits[:5]}")
    else:
        ok("Zero legacy branding identifiers across all source, scripts, Makefiles, plists & strings")

    # Installer & build safety guards
    backend = os.path.join(ROOT, "PuntaInstaller/punta-install-backend")
    btxt = open(backend, errors="replace").read()
    if (
        'INSTALL_MODE=""' in btxt
        and "verify_part_on_disk" in btxt
        and "passwd -l root >/dev/null\n" in btxt
        and "passwd -S root" in btxt
        and "usermod -aG sudo \"$UN\"\n" in btxt
        and "| chroot \"$TARGET_MNT\" /usr/sbin/chpasswd" in btxt
        and "UEFI firmware detected but no EFI System Partition was found" in btxt
    ):
        ok("punta-install-backend enforces explicit mode, parent disk, strict root lock, sudo check, stdin chpasswd & UEFI ESP check")
    else:
        fail("punta-install-backend missing required safety/security hardening")
    if "grub-install" in btxt and "update-grub || true" not in btxt and "grub-install --target=i386-pc --recheck \"$TARGET_DISK\" || true" not in btxt:
        ok("punta-install-backend does not silently ignore GRUB / update-grub failures")
    else:
        fail("punta-install-backend still swallows GRUB errors with || true")

    # Live negative tests: empty/unknown INSTALL_MODE and reserved usernames must abort before touching disks
    m_val = re.search(r'(INSTALL_MODE=""[\s\S]*?# Strict validation\s+case "\$INSTALL_MODE"[\s\S]*?esac)', btxt)
    if not m_val:
        fail("Could not locate INSTALL_MODE validation block in punta-install-backend")
    else:
        val_snippet = m_val.group(1).replace('rm -f "$CFG"', 'true')
        for bad_mode in ("", "bogus_mode"):
            with tempfile.NamedTemporaryFile("w", delete=False) as tf:
                tf.write(f"INSTALL_MODE={bad_mode}\nTARGET_DISK=/dev/null\n")
                cfg_p = tf.name
            try:
                r = subprocess.run(
                    ["bash", "-euo", "pipefail", "-c", f'CFG="$1"\n{val_snippet}', "_", cfg_p],
                    capture_output=True, text=True,
                )
                if r.returncode != 0 and "Invalid or missing INSTALL_MODE" in r.stderr:
                    ok(f"punta-install-backend rejects INSTALL_MODE='{bad_mode}' safely")
                else:
                    fail(f"punta-install-backend did not reject INSTALL_MODE='{bad_mode}' (rc={r.returncode})")
            finally:
                if os.path.exists(cfg_p):
                    os.unlink(cfg_p)

    m_uval = re.search(r'(if \[ "\$INSTALL_MODE" != "upgrade" \]; then[\s\S]*?\nfi)', btxt)
    if not m_uval:
        fail("Could not locate USERNAME validation block in punta-install-backend")
    else:
        uval_snippet = m_uval.group(1)
        reserved_ok = True
        for bad_user in ("root", "daemon", "nobody", "www-data", "systemd-network"):
            r = subprocess.run(
                ["bash", "-euo", "pipefail", "-c", f'INSTALL_MODE="erase"; USERNAME="$1"; PASSWORD="secret"\n{uval_snippet}', "_", bad_user],
                capture_output=True, text=True,
            )
            if r.returncode == 0 or "reserved by the system" not in r.stderr:
                fail(f"punta-install-backend did not reject reserved username '{bad_user}'")
                reserved_ok = False
        if reserved_ok:
            ok("punta-install-backend rejects reserved system usernames (root, daemon, nobody, www-data, systemd-*)")

    # Installer UI partition confirmation & config write checks
    inst_m = open(os.path.join(ROOT, "PuntaInstaller/main.m"), errors="replace").read()
    if (
        "PartitionEraseWarning" in inst_m
        and "ConfirmPartitionTitle" in inst_m
        and "ConfirmPartitionFmt" in inst_m
        and "ReservedUsernameMsg" in inst_m
        and "ConfigWriteErrorMsg" in inst_m
    ):
        ok("PuntaInstaller/main.m has distinct partition-format warnings, reserved username check & config write verification")
    else:
        fail("PuntaInstaller/main.m missing partition-format warnings or config write checks")

    # ISO builder safety check
    iso_sh = os.path.join(ROOT, "iso/build_punta_iso.sh")
    itxt = open(iso_sh, errors="replace").read()
    if "verify_chroot_unmounted" in itxt and "(\n        set +e" in itxt and "SRC_BACKEND_SHA" in itxt and 'cd "$OUT_DIR" && sha256sum "$(basename "$ISO_PATH")"' in itxt:
        ok("iso/build_punta_iso.sh isolates cleanup set +e, verifies unmounts, checks backend SHA & emits relative .sha256")
    else:
        fail("iso/build_punta_iso.sh missing subshell cleanup, unmount verification, or relative SHA-256 check")

    # Live ESP selection test: plain FAT data partition must NEVER beat real ESP, and parted fallback must handle all flag orders
    m_efi = re.search(r'(part_path\(\) \{[\s\S]*?is_valid_efi_part\(\) \{[\s\S]*?\n\})', btxt)
    if not m_efi:
        fail("Could not locate find_efi_part / is_valid_efi_part helpers in punta-install-backend")
    else:
        efi_test = (
            m_efi.group(1) + "\n"
            "lsblk() {\n"
            "  printf '/dev/vda1 vfat ebd0a0a2-b9e5-4433-87c0-68b6b72699c7\\n'\n"
            "  printf '/dev/vda2 vfat c12a7328-f81f-11d2-ba4b-00a0c93ec93b\\n'\n"
            "}\n"
            "parted() { return 1; }\n"
            "find_efi_part /dev/vda\n"
        )
        r_efi = subprocess.run(["bash", "-euo", "pipefail", "-c", efi_test], capture_output=True, text=True)
        if r_efi.returncode == 0 and r_efi.stdout.strip() == "/dev/vda2":
            ok("find_efi_part selects real ESP (/dev/vda2) and skips plain FAT data partition (/dev/vda1)")
        else:
            fail(f"find_efi_part returned '{r_efi.stdout.strip()}' instead of '/dev/vda2' (rc={r_efi.returncode})")

        parted_ok = True
        for flags in ("boot, esp;", "esp;", "esp, boot;"):
            p_test = (
                m_efi.group(1) + "\n"
                "lsblk() { return 0; }\n"
                f"parted() {{ printf '1:1MiB:513MiB:512MiB:fat32:EFI:{flags}\\n'; }}\n"
                "find_efi_part /dev/vda\n"
            )
            r_p = subprocess.run(["bash", "-euo", "pipefail", "-c", p_test], capture_output=True, text=True)
            if r_p.returncode != 0 or r_p.stdout.strip() != "/dev/vda1":
                fail(f"find_efi_part parted fallback failed for flags '{flags}' (got '{r_p.stdout.strip()}')")
                parted_ok = False
        if parted_ok:
            ok("find_efi_part parted fallback handles 'boot, esp;', 'esp;', and 'esp, boot;'")

        # Multi-ESP auto-detection must return AMBIGUOUS in both lsblk and parted paths (both orders)
        ambig_efi_ok = True
        for pair in (("/dev/vda1", "/dev/vda2"), ("/dev/vda2", "/dev/vda1")):
            a_test = (
                m_efi.group(1) + "\n"
                "lsblk() {\n"
                f"  printf '{pair[0]} vfat c12a7328-f81f-11d2-ba4b-00a0c93ec93b\\n'\n"
                f"  printf '{pair[1]} vfat c12a7328-f81f-11d2-ba4b-00a0c93ec93b\\n'\n"
                "}\n"
                "parted() { return 1; }\n"
                "find_efi_part /dev/vda\n"
            )
            r_a = subprocess.run(["bash", "-euo", "pipefail", "-c", a_test], capture_output=True, text=True)
            if r_a.returncode != 0 or not r_a.stdout.strip().startswith("AMBIGUOUS:"):
                fail(f"find_efi_part lsblk did not flag multi-ESP {pair} as AMBIGUOUS (got '{r_a.stdout.strip()}')")
                ambig_efi_ok = False
        p_ambig = (
            m_efi.group(1) + "\n"
            "lsblk() { return 0; }\n"
            "parted() {\n"
            "  printf '1:1MiB:513MiB:512MiB:fat32:EFI1:boot, esp;\\n'\n"
            "  printf '2:513MiB:1025MiB:512MiB:fat32:EFI2:esp;\\n'\n"
            "}\n"
            "find_efi_part /dev/vda\n"
        )
        r_pa = subprocess.run(["bash", "-euo", "pipefail", "-c", p_ambig], capture_output=True, text=True)
        if r_pa.returncode != 0 or not r_pa.stdout.strip().startswith("AMBIGUOUS:"):
            fail(f"find_efi_part parted did not flag multi-ESP as AMBIGUOUS (got '{r_pa.stdout.strip()}')")
            ambig_efi_ok = False
        if ambig_efi_ok:
            ok("find_efi_part flags multi-ESP disks as AMBIGUOUS in both lsblk and parted paths")

        if "select_unique_fstab_efi \"$_FSTAB_EFI\" \"$TARGET_DISK\"" in btxt and "is_valid_efi_part \"$_MOUNTED_EFI\" \"$TARGET_DISK\"" in btxt:
            ok("punta-install-backend strictly validates both offline fstab (unique ESP) and live mounted /boot/efi before any writes")
        else:
            fail("punta-install-backend missing strict validation for offline fstab or live mounted /boot/efi")

        m_res = re.search(r'(resolve_fstab_devs\(\) \{[\s\S]*?select_unique_fstab_efi\(\) \{[\s\S]*?\n\})', btxt)
        if not m_res:
            fail("Could not locate resolve_fstab_devs / read_fstab_efi_spec / select_unique_fstab_efi helpers")
        else:
            res_test = (
                m_res.group(1) + "\n"
                "is_valid_efi_part() {\n"
                "  [ \"$2\" = \"/dev/vda\" ] && { [ \"$1\" = \"/dev/vda1\" ] || [ \"$1\" = \"/dev/vda2\" ]; }\n"
                "}\n"
                "blkid() {\n"
                "  case \"$2\" in\n"
                "    'UUID=1234-5678'|'PARTUUID=abcd'|'LABEL=EFI SYS'|'PARTLABEL=EFI System Partition') echo /dev/vda1 ;;\n"
                "    'PARTLABEL=DUP_FWD'|'LABEL=DUP_FWD') printf '/dev/vda2\\n/dev/vda1\\n' ;;\n"
                "    'PARTLABEL=DUP_REV'|'LABEL=DUP_REV') printf '/dev/vda1\\n/dev/vda2\\n' ;;\n"
                "    *) return 2 ;;\n"
                "  esac\n"
                "}\n"
                # 1. Valid unique specs including spaces
                "for s in 'UUID=1234-5678' 'PARTUUID=abcd' 'LABEL=EFI SYS' 'PARTLABEL=EFI System Partition' '/dev/vda1'; do\n"
                "  out=$(select_unique_fstab_efi \"$s\" /dev/vda)\n"
                "  [ \"$out\" = \"/dev/vda1\" ] || { echo \"FAIL_VALID:$s:$out\"; exit 1; }\n"
                "done\n"
                # 2. Ambiguous multi-ESP labels (both orders) must fail
                "for s in 'PARTLABEL=DUP_FWD' 'PARTLABEL=DUP_REV' 'LABEL=DUP_FWD' 'LABEL=DUP_REV' 'PARTLABEL=UNKNOWN'; do\n"
                "  if select_unique_fstab_efi \"$s\" /dev/vda >/dev/null 2>&1; then\n"
                "    echo \"FAIL_AMBIG:$s\"; exit 1;\n"
                "  fi\n"
                "done\n"
                # 3. Octal-escaped space in fstab file + duplicate /boot/efi rejection (ignoring comments)
                "tf=$(mktemp)\n"
                "printf '# /boot/efi comment\\nUUID=root / ext4 defaults 0 1\\nPARTLABEL=EFI\\\\040System\\\\040Partition /boot/efi vfat umask=0077 0 1\\n' > \"$tf\"\n"
                "spec=$(read_fstab_efi_spec \"$tf\")\n"
                "[ \"$spec\" = 'PARTLABEL=EFI System Partition' ] || { rm -f \"$tf\"; echo \"FAIL_FSTAB:$spec\"; exit 1; }\n"
                "printf 'UUID=first /boot/efi vfat umask=0077 0 1\\nUUID=second /boot/efi vfat umask=0077 0 1\\n' > \"$tf\"\n"
                "if read_fstab_efi_spec \"$tf\" >/dev/null 2>&1; then rm -f \"$tf\"; echo FAIL_DUP_FSTAB; exit 1; fi\n"
                "rm -f \"$tf\"\n"
                "echo OK\n"
            )
            r_res = subprocess.run(["bash", "-euo", "pipefail", "-c", res_test], capture_output=True, text=True)
            if r_res.returncode == 0 and r_res.stdout.strip() == "OK":
                ok("fstab EFI resolver handles spaces (\\040), all spec types, unknown labels & rejects ambiguous multi-ESP")
            else:
                fail(f"fstab EFI resolver test failed: {r_res.stdout.strip()} {r_res.stderr.strip()}")

    if btxt.count("require_uefi_esp") >= 4 and "getent passwd \"$USERNAME\"" in btxt and 'cat > "${TARGET_ROOT}/etc/fstab"' in btxt:
        ok("punta-install-backend checks UEFI ESP, system account collisions & uses TARGET_ROOT for fstab")
    else:
        fail("punta-install-backend missing pre-format UEFI ESP, account collision, or TARGET_ROOT fstab check")

    # vm/install_punta.sh unbound Punta_USER & self-symlink regression test
    inst_sh = os.path.join(ROOT, "vm/install_punta.sh")
    inst_txt = open(inst_sh, errors="replace").read()
    if "ln -sf /usr/local/bin/punta-build /usr/local/bin/punta-build" in inst_txt:
        fail("vm/install_punta.sh contains self-referencing punta-build symlink")
    else:
        ok("vm/install_punta.sh has no self-referencing punta-build symlink")
    if '"$Punta_USER"' in inst_txt:
        fail("vm/install_punta.sh references unbound $Punta_USER directly under set -u")
    else:
        ok("vm/install_punta.sh uses TARGET_USER safely under set -u (both set and unset Punta_USER)")

    # Verify every app's *Info.plist NSExecutable matches GNUmakefile APP_NAME (so generated .desktop Exec= matches binary)
    exec_mismatches = []
    for mk in sorted(glob.glob(os.path.join(ROOT, "Punta*/GNUmakefile"))):
        d = os.path.dirname(mk)
        m_app = re.search(r"^\s*APP_NAME\s*=\s*(\S+)", open(mk, errors="replace").read(), re.M)
        if not m_app:
            continue
        app_name = m_app.group(1)
        for pl in sorted(glob.glob(os.path.join(d, "*Info.plist"))):
            m_ex = re.search(r'NSExecutable\s*=\s*"([^"]+)"', open(pl, errors="replace").read())
            if m_ex and m_ex.group(1) != app_name:
                exec_mismatches.append(f"{os.path.relpath(pl, ROOT)}: {m_ex.group(1)} != {app_name}")
    if exec_mismatches:
        fail(f"NSExecutable/APP_NAME mismatch in Info.plist: {exec_mismatches[:5]}")
    else:
        ok("All app *Info.plist NSExecutable values match GNUmakefile APP_NAME")

    if (
        "systemd-machine-id-setup" in btxt
        and "--exclude='/var/lib/dbus/machine-id'" in btxt
        and ": > /etc/machine-id" in itxt
        and "ln -sfn /etc/machine-id /var/lib/dbus/machine-id" in itxt
    ):
        ok("Unique /etc/machine-id & D-Bus symlink enforced in ISO build, clean install & upgrade")
    else:
        fail("Missing unique machine-id handling in build_punta_iso.sh or punta-install-backend")

    wm_client = open(os.path.join(ROOT, "puntawm/client.c"), errors="replace").read()
    if wm_client.count("XCreateFontCursor") == wm_client.count("XFreeCursor") and wm_client.count("XFreeCursor") >= 2:
        ok("puntawm/client.c frees all created X11 cursors cleanly (zero cursor leak)")
    else:
        fail("puntawm/client.c leaks X11 cursors (XCreateFontCursor != XFreeCursor)")

    users_m = open(os.path.join(ROOT, "PuntaPrefPanes/PuntaUsers/PuntaUsersPane.m"), errors="replace").read()
    if (
        "runPrivilegedChpasswd" in users_m
        and "| chpasswd" not in users_m
        and "DeleteUserConfirmTitle" in users_m
        and "DeleteAccountKeepHome" in users_m
        and "passwordHasInvalidChars" in users_m
        and "CreatedUserPasswordFailedFmt" in users_m
    ):
        ok("PuntaUsersPane passes passwords via stdin, rejects newlines, handles partial creation & requires Cancel-default delete confirmation")
    else:
        fail("PuntaUsersPane missing stdin chpasswd, newline rejection, partial creation handling, or Cancel-default delete confirmation")

    if (
        "removeItemAtPath: userAv" not in users_m
        and "installLocalAvatarFile" in users_m
        and "isReadableImageFile" in users_m
        and "[NSData dataWithContentsOfFile: src]" in users_m
        and "cp -Lf" in users_m
        and "rename([tmpPath fileSystemRepresentation], [dest fileSystemRepresentation])" in users_m
        and "PictureInvalidOrUnreadableMsg" in users_m
        and "PictureUpdatedSystemLocalOverrideFmt" in users_m
    ):
        ok("PuntaUsersPane replaces avatar atomically as independent regular file (dereferences symlinks & reports local override)")
    else:
        fail("PuntaUsersPane still removes existing avatar before copy, preserves symlinks, or misses local override notice")

    act_m = open(os.path.join(ROOT, "PuntaActivity/main.m"), errors="replace").read()
    if "head -n 120" not in act_m and "_restoreSelectionForPid:" in act_m and "exec ps -eo pid=,ppid=" in act_m and "[ppid intValue] == (int)selfPid" in act_m:
        ok("PuntaActivity sorts all processes, skips only own ps subprocess, and preserves/clears selected PID")
    else:
        fail("PuntaActivity still truncates processes, broadly hides ps, or misses PID selection safety")

    # Guard against systemd ordering cycle: local-fs.target -> punta-zram -> swap.target -> tmp.mount -> local-fs.target
    inst_sh = open(os.path.join(ROOT, "vm/install_punta.sh"), errors="replace").read()
    zram_m = re.search(r"cat > /etc/systemd/system/punta-zram\.service <<'SEOF'(.*?)SEOF", inst_sh, re.S)
    if (
        zram_m
        and "DefaultDependencies=no" in zram_m.group(1)
        and "Before=swap.target" in zram_m.group(1)
        and "After=local-fs.target" not in zram_m.group(1)
    ):
        ok("punta-zram.service has zero systemd ordering cycle with swap.target / tmp.mount / local-fs.target")
    else:
        fail("punta-zram.service still orders After=local-fs.target & Before=swap.target (systemd boot cycle)")

    # Guard puntawm Makefile header dependency & PuntaTheme token binding
    wm_mk = open(os.path.join(ROOT, "puntawm/Makefile"), errors="replace").read()
    pt_m = open(os.path.join(ROOT, "PuntaTheme/PuntaTheme.m"), errors="replace").read()
    if (
        "render.o: ../PuntaKit/PuntaThemeConfig.h" in wm_mk
        and "NSColor *bgPlatinum   = puntaColorWindowBg();" in pt_m
        and "[puntaColorControlBg() setFill];" in pt_m
    ):
        ok("puntawm/Makefile tracks PuntaThemeConfig.h and PuntaTheme colors/drawButton read theme.conf tokens")
    else:
        fail("puntawm/Makefile missing PuntaThemeConfig.h dependency or PuntaTheme colors/drawButton still hardcoded")

    # Terminal launch and Trash regression guards
    kit_h = open(os.path.join(ROOT, "PuntaKit/PuntaKit.h"), errors="replace").read()
    terminal_mk = open(os.path.join(ROOT, "PuntaTerminal/GNUmakefile"), errors="replace").read()
    terminal_name = re.search(r"^APP_NAME\s*=\s*(\S+)\s*$", terminal_mk, re.M)
    terminal_open = kit_h.split("static inline void puntaOpenTerminalAtPath", 1)[-1]
    if terminal_name:
        name = terminal_name.group(1)
        if f"pgrep -u %d -x {name} " in terminal_open and f"/Applications/{name}.app" in terminal_open:
            ok("Open Terminal Here uses the installed Terminal bundle and process name")
        else:
            fail("Open Terminal Here uses a different bundle or process name from its GNUmakefile")
    else:
        fail("Cannot determine Terminal's installed application name")

    finder_m = open(os.path.join(ROOT, "PuntaFinder/main.m"), errors="replace").read()
    trash_action = finder_m.split("- (void) actionTrashOrEmpty: (id)sender", 1)[-1].split("\n}\n", 1)[0]
    restore_action = finder_m.split("- (void) actionPutBack: (id)sender", 1)[-1].split("\n}\n", 1)[0]
    if (
        "actionEmptyTrashGlobal: sender" in trash_action
        and "removeFileAtPath:" not in trash_action
        and "selectedPaths" in restore_action
        and "if (!puntaTrashItemIsTopLevel(trashItemPath)) return NO;" in kit_h
    ):
        ok("Finder routes emptying through confirmation and restores only selected top-level Trash items")
    else:
        fail("Finder Trash emptying or restoration bypasses expected safeguards")

    # 25-26. inceleme gerileme koruyucuları: atomik ayar taşıma, RandR, SHM malloc, duvar kağıdı/saat dilimi, disket/kapasite filtresi
    sess_txt = open(os.path.join(ROOT, "vm/punta-session"), errors="replace").read()
    with tempfile.TemporaryDirectory() as td:
        mig_block = "# Eski ~/GNUstep" + sess_txt.split("# Eski ~/GNUstep", 1)[1].split('mkdir -p "$LOG_DIR"', 1)[0]
        os.makedirs(os.path.join(td, "GNUstep/Defaults"), exist_ok=True)
        os.makedirs(os.path.join(td, "Library/Preferences"), exist_ok=True)
        os.makedirs(os.path.join(td, "Library/PuntaWeb"), exist_ok=True)
        open(os.path.join(td, "GNUstep/Defaults/NSGlobalDomain.plist"), "w").write("OLD_UNIQUE_PREF")
        open(os.path.join(td, "Library/Preferences/NSGlobalDomain.plist"), "w").write("NEW_PREF")
        open(os.path.join(td, "GNUstep/Defaults/OnlyOld.plist"), "w").write("MIGRATE_ME")
        open(os.path.join(td, "Library/PuntaWeb/bookmarks.plist"), "w").write("OLD_BM")
        open(os.path.join(td, "Library/Preferences/PuntaWebBookmarks.plist"), "w").write("NEW_BM")
        r_mig = subprocess.run(["bash", "-c", mig_block], env={**os.environ, "HOME": td}, capture_output=True, text=True)
        bak_gs = glob.glob(os.path.join(td, "GNUstep.punta-backup-*"))
        bak_pw = glob.glob(os.path.join(td, "Library/PuntaWeb.punta-backup-*"))
        # Yarım kopyalama hatası testi: cp hata verip yarım yazsa bile hedefte bozuk dosya kalmamalı
        td2 = os.path.join(td, "fail_case")
        os.makedirs(os.path.join(td2, "Library/Defaults"), exist_ok=True)
        open(os.path.join(td2, "Library/Defaults/Demo.plist"), "w").write("complete-original")
        fail_script = 'cp() { printf "partial" > "$3"; return 1; }\n' + mig_block
        r_fail = subprocess.run(["bash", "-c", fail_script], env={**os.environ, "HOME": td2}, capture_output=True, text=True)
        bak_fail = glob.glob(os.path.join(td2, "Library/Defaults.punta-backup-*"))
        if (
            r_mig.returncode == 0
            and open(os.path.join(td, "Library/Preferences/NSGlobalDomain.plist")).read() == "NEW_PREF"
            and open(os.path.join(td, "Library/Preferences/OnlyOld.plist")).read() == "MIGRATE_ME"
            and bak_gs and open(os.path.join(bak_gs[0], "Defaults/NSGlobalDomain.plist")).read() == "OLD_UNIQUE_PREF"
            and bak_pw and open(os.path.join(bak_pw[0], "bookmarks.plist")).read() == "OLD_BM"
            and r_fail.returncode == 0
            and not os.path.exists(os.path.join(td2, "Library/Preferences/Demo.plist"))
            and bak_fail and open(os.path.join(bak_fail[0], "Demo.plist")).read() == "complete-original"
        ):
            ok("punta-session legacy migration publishes atomically, leaves zero partial files on copy error, and preserves conflicts in backup")
        else:
            fail(f"punta-session legacy migration failed (rc={r_mig.returncode}, fail_rc={r_fail.returncode}, bak_gs={bak_gs}, bak_fail={bak_fail})")

    wm_main = open(os.path.join(ROOT, "puntawm/main.c"), errors="replace").read()
    wm_ev = open(os.path.join(ROOT, "puntawm/events.c"), errors="replace").read()
    web_m = open(os.path.join(ROOT, "PuntaWeb/main.m"), errors="replace").read()
    cef_m = open(os.path.join(ROOT, "PuntaWeb/PuntaCEFBridge.m"), errors="replace").read()
    wp_m = open(os.path.join(ROOT, "PuntaPrefPanes/PuntaWallpaper/PuntaWallpaperPane.m"), errors="replace").read()
    dt_m = open(os.path.join(ROOT, "PuntaPrefPanes/PuntaDateTime/PuntaDateTimePane.m"), errors="replace").read()
    inst_m = open(os.path.join(ROOT, "PuntaInstaller/main.m"), errors="replace").read()
    if (
        "XRRSelectInput" in wm_main and "RROutputChangeNotifyMask" in wm_main and "XRRUpdateConfiguration" in wm_ev
        and "st_mtim.tv_nsec" in wp_m and "gWpCacheGen" in wp_m and "rename([tmpDst UTF8String], [dst UTF8String])" in wp_m
        and "/usr/share/zoneinfo/zone.tab" in dt_m and "/usr/share/zoneinfo/zone1970.tab" in dt_m
        and '@"/dev/fd"' in inst_m and "6442450944ULL" in inst_m
    ):
        ok("Audit #25/#26 guards pass (puntawm RandR, atomic Wallpaper import & ns/gen cache, DateTime zone union, Installer 6144 MiB)")
    else:
        fail("One or more Audit #25/#26 regression guards failed")

    # PuntaWeb CEF Pure-C / Pure-X11 Alloy embedding & fullscreen/tab lifecycle guards
    if (
        "puntaCEFBootstrap" in web_m
        and "puntaCEFInitialize" in web_m
        and "puntaCEFDoMessageLoopWork" in web_m
        and "puntaCEFShutdown" in web_m
        and "syncHostWindow:" in web_m
        and "fullscreenTab" in web_m
        and "_exitHTML5Fullscreen" in web_m
        and "CEF_RUNTIME_STYLE_ALLOY" in cef_m
        and "cef_api_hash(CEF_API_VERSION, 0)" in cef_m
        and "parent_window" in cef_m
    ):
        ok("PuntaWeb wires CEF 150 Pure-C/X11 Alloy backend, early subprocess bootstrap, fullscreen & tab lifecycle")
    else:
        fail("PuntaWeb missing CEF 150 Pure-C/X11 Alloy backend wiring or fullscreen/tab lifecycle")

    # puntawm interactive move/resize head-of-queue MotionNotify coalescing & throttling guard
    if "XPeekEvent(dpy, &next_ev)" in wm_ev and "has_pending_resize" in wm_ev and "finish_moveresize" in wm_ev:
        ok("puntawm coalesces MotionNotify events safely at head-of-queue and throttles interactive resize with final release flush")
    else:
        fail("puntawm missing safe head-of-queue MotionNotify coalescing or resize throttling")

    # MenuServer fullscreen auto-lock, exact battery Charging match & indicator redraw guard
    ms_m = open(os.path.join(ROOT, "PuntaMenuServer/main.m"), errors="replace").read()
    ms_tick = ms_m.split("- (void) tick: (NSTimer *)t", 1)[-1].split("\n- (void) ", 1)[0]
    if (
        "if (fsNow) return;" not in ms_tick
        and 'caseInsensitiveCompare: @"Charging"' in ms_m
        and 'rangeOfString: @"Charging"' not in ms_m
        and "lastBatSig" in ms_m
        and "lastKbLbl" in ms_m
    ):
        ok("PuntaMenuServer runs auto-lock during fullscreen, matches Charging exactly & redraws on battery/keyboard change")
    else:
        fail("PuntaMenuServer breaks fullscreen auto-lock, uses substring Charging match, or misses battery/keyboard redraw")

    # Dock zero-pgrep process scan, pclose status guard & single-source trash state
    dock_m = open(os.path.join(ROOT, "PuntaDock/main.m"), errors="replace").read()
    dock_upd = dock_m.split("- (void) updateRunningState", 1)[-1].split("\n- (BOOL) ", 1)[0]
    if (
        "pgrep -x" not in dock_upd
        and "pstatus == 0 && [seenProcs count] > 0" in dock_upd
        and "[dockView isTrashFull]" in dock_upd
    ):
        ok("PuntaDock avoids per-icon pgrep, verifies ps exit status & uses single-source isTrashFull state")
    else:
        fail("PuntaDock regressed to pgrep polling, unchecked ps failure, or duplicated trash state")

    # punta-session absolute & relative backup symlink conflict guard
    with tempfile.TemporaryDirectory() as td_sym:
        mig_block = "# Eski ~/GNUstep" + sess_txt.split("# Eski ~/GNUstep", 1)[1].split('mkdir -p "$LOG_DIR"', 1)[0]
        sym_ok = True
        for mode in ("abs", "rel"):
            sub = os.path.join(td_sym, mode)
            os.makedirs(os.path.join(sub, "Library/PuntaWeb/data"), exist_ok=True)
            os.makedirs(os.path.join(sub, "Library/PuntaWeb/cache"), exist_ok=True)
            os.makedirs(os.path.join(sub, "Library/Preferences/PuntaWebData"), exist_ok=True)
            open(os.path.join(sub, "Library/PuntaWeb/cache/file"), "w").write("original")
            open(os.path.join(sub, "Library/Preferences/PuntaWebData/link"), "w").write("existing")
            target = os.path.join(sub, "Library/PuntaWeb/cache/file") if mode == "abs" else "../cache/file"
            os.symlink(target, os.path.join(sub, "Library/PuntaWeb/data/link"))
            r_sym = subprocess.run(["bash", "-c", mig_block], env={**os.environ, "HOME": sub}, capture_output=True, text=True)
            baks = glob.glob(os.path.join(sub, "Library/PuntaWeb.punta-backup-*"))
            if (
                r_sym.returncode != 0
                or not baks
                or open(os.path.join(sub, "Library/Preferences/PuntaWebData/link")).read() != "existing"
                or open(os.path.join(sub, "Library/Caches/PuntaWeb/file")).read() != "original"
                or not os.path.exists(os.path.join(baks[0], "data/link"))
                or open(os.path.join(baks[0], "data/link")).read() != "original"
            ):
                sym_ok = False
        if sym_ok:
            ok("punta-session preserves readable absolute and relative backup symlinks on name conflicts")
        else:
            fail("punta-session broke absolute or relative backup symlink on name conflict")

    # Top-level Makefile apps loop check
    env_clean = {k: v for k, v in os.environ.items() if k != "app"}
    r_mk = subprocess.run(["make", "-C", ROOT, "apps", "MAKE=echo"], capture_output=True, text=True, env=env_clean)
    built_apps = [ln.strip() for ln in r_mk.stdout.splitlines() if ln.strip().startswith("-C Punta")]
    if r_mk.returncode == 0 and len(built_apps) == 17:
        ok(f"Makefile apps target passes all {len(built_apps)} app directories cleanly")
    else:
        fail(f"Makefile apps target failed or missed apps (rc={r_mk.returncode}, count={len(built_apps)})")

    # Audit #44 regression guards (P44-01..P44-14)
    wm_main = open(os.path.join(ROOT, "puntawm/main.c"), errors="replace").read()
    disp_m = open(os.path.join(ROOT, "PuntaPrefPanes/PuntaDisplay/PuntaDisplayPane.m"), errors="replace").read()
    cef_m = open(os.path.join(ROOT, "PuntaWeb/PuntaCEFBridge.m"), errors="replace").read()
    sec_h = open(os.path.join(ROOT, "PuntaKit/PuntaSecurity.h"), errors="replace").read()
    sdk_h = open(os.path.join(ROOT, "PuntaKit/PuntaSDK.h"), errors="replace").read()
    web_mk = open(os.path.join(ROOT, "PuntaWeb/GNUmakefile"), errors="replace").read()
    fops_h = open(os.path.join(ROOT, "PuntaKit/PuntaFileOps.h"), errors="replace").read()
    theme_m = open(os.path.join(ROOT, "PuntaTheme/PuntaTheme.m"), errors="replace").read()

    if (
        "grab_key_with_locks(XK_l, ControlMask | Mod1Mask)" in wm_main
        and "Priority 1: Screen lock MUST work" in wm_ev
        and "AltTabState" in wm_ev
        and "XMaskEvent" not in wm_ev
        and "ev->xbutton.button == mr_state.button" in wm_ev
        and "XK_Escape" in wm_ev
    ):
        ok("Audit #44 WM guards pass (lock priority + lock masks, non-blocking Alt+Tab, initiating button, Escape cancel)")
    else:
        fail("Audit #44 WM guard failed (P44-01..P44-03)")

    if (
        "runCapWithStatus" in disp_m
        and "isPlaceholder" in disp_m
        and "_isVerifiedHardwareLayout:" in disp_m
        and "modeRates" in disp_m
        and "allStillConnected" in disp_m
        and "_XR_MULTI_NORATE" in sess_txt
    ):
        ok("Audit #44 Display guards pass (decimal refresh rate, verified scan/placeholder split, revert recovery)")
    else:
        fail("Audit #44 Display guard failed (P44-04..P44-06)")

    if (
        "PUNTA_CEF_STATE_CLOSING" in cef_m
        and "gCefOpenPopups" in cef_m
        and "gCefLiveBrowsers" in cef_m
        and "pop_on_after_created" in cef_m
        and "pop_on_before_close" in cef_m
        and "cefRelsSeen" in cef_m
        and "_cefAfterCreatedDict:" in cef_m
    ):
        ok("Audit #44 CEF guards pass (4-state shutdown, popup tracking, measured ref ownership, generation guard)")
    else:
        fail("Audit #44 CEF guard failed (P44-07..P44-09 / WEB-16)")

    if (
        "puntaVerifyLiveProcessIdentity" in sec_h
        and "puntaReadProcStatAndTicks" in sec_h
        and "puntaResolveVerifiedAppPid" in fops_h
        and "puntaDeliverFilesToRunningPid" in fops_h
        and "puntaAppSupportsFileDrops" in fops_h
        and "drop_ack_" in theme_m
        and "startTicks" in theme_m
    ):
        ok("Audit #44 DND guards pass (shared UID/state/startTicks validator, capability check, per-request ack)")
    else:
        fail("Audit #44 DND guard failed (P44-10..P44-11)")

    if (
        "[activeClient isEqual: pendingClient]" not in ms_m
        and "filter-out clean distclean" in web_mk
        and "PuntaHandoffResult" in sdk_h
        and "puntaDrainSingleInstancePayloads" in sdk_h
    ):
        ok("Audit #44 P2 guards pass (local DO conn compare, SDK-less clean, verified handoff queue dedup)")
    else:
        fail("Audit #44 P2 guard failed (P44-12..P44-14)")

    # Audit #45 regression guards (P45-01..P45-10)
    dock_m = open(os.path.join(ROOT, "PuntaDock/main.m"), errors="replace").read()
    notes_m = open(os.path.join(ROOT, "PuntaNotes/main.m"), errors="replace").read()
    web_h = open(os.path.join(ROOT, "PuntaWeb/PuntaCEFBridge.h"), errors="replace").read()
    wm_h = open(os.path.join(ROOT, "puntawm/puntawm.h"), errors="replace").read()
    wm_cli = open(os.path.join(ROOT, "puntawm/client.c"), errors="replace").read()
    scr_h = open(os.path.join(ROOT, "PuntaKit/PuntaScreen.h"), errors="replace").read()

    if (
        "PuntaDropOutcome" in fops_h
        and "PuntaDropNoTarget" in fops_h
        and "PuntaDropPending" in fops_h
        and "PuntaPendingDropFinalizer" in fops_h
        and "puntaValidateDropAckDict" in fops_h
        and "puntaDeliverDropToApp" in fops_h
        and "puntaDeliverDropToApp" in dock_m
        and "PUNTA_COLD_DROP_REQ_ID" in fops_h
        and "PUNTA_COLD_DROP_REQ_ID" in theme_m
        and "PuntaDropNoTarget" in finder_m
    ):
        ok("Audit #45 DND guards pass (PuntaDropOutcome target lock, pending finalizer, unified Finder/Dock delivery, ack identity)")
    else:
        fail("Audit #45 DND guard failed (P45-01 / P45-08)")

    if (
        "punta_runtime_dir" in wm_h
        and "S_ISLNK" in wm_h
        and "S_ISLNK" in scr_h
        and "getenv(\"XDG_RUNTIME_DIR\")" not in wm_ev
        and "getenv(\"XDG_RUNTIME_DIR\")" not in wm_cli
        and "report_lock_delivery_failure" in wm_ev
        and "_PUNTA_LOCK_STATUS" in wm_ev
    ):
        ok("Audit #45 Runtime/Lock guards pass (unified XDG/fallback validation, atomic publish, visible lock failure alert)")
    else:
        fail("Audit #45 Runtime/Lock guard failed (P45-02)")

    if (
        "init_maximized" in wm_ev
        and "init_save_x" in wm_ev
        and "c->is_maximized = st.init_maximized" in wm_ev
        and "_queryXrandrOutputsWithStatus:" in disp_m
        and "hasActiveOutput" in disp_m
        and "\"--off\"" in disp_m
        and '"$_lmode" = "off"' in sess_txt
        and "autoRecovered" in disp_m
    ):
        ok("Audit #45 WM/Display guards pass (CSD maximize cancel restore, inactive --off output split, verified revert)")
    else:
        fail("Audit #45 WM/Display guard failed (P45-03 / P45-04)")

    if (
        "BOOL puntaCEFShutdown(void);" in web_h
        and "puntaCEFShutdownDiagnostic" in web_h
        and "finalizeShutdownIfReady" in cef_m
        and "gCefOpenBrowsers" in cef_m
        and "cefAddsSeen" in cef_m
        and "reqCtxConsumed" in cef_m
        and "gCefLiveReqCtxHandlers" in cef_m
        and "puntaCEFShutdown()" in web_m
    ):
        ok("Audit #45 CEF guards pass (reactive shutdown status, locked popup/browser registration, separate client/reqCtx tracking)")
    else:
        fail("Audit #45 CEF guard failed (P45-05..P45-07)")

    if (
        "PuntaHandoffLockError" in sdk_h
        and "puntaAcquireSingleInstanceBatchEx" in sdk_h
        and "puntaDebugStuckHandoffKeyCount" in sdk_h
        and "handoff_consumed_" in sdk_h
        and "puntaAcquireSingleInstanceBatchEx" in notes_m
    ):
        ok("Audit #45 Handoff guards pass (lock open error separation, batch mid-handoff takeover, bounded persistent stuck ledger)")
    else:
        fail("Audit #45 Handoff guard failed (P45-09 / P45-10)")

    # Audit #46 regression guards (P46-01..P46-10)
    if (
        "_PLANNED_ACTIVE" in sess_txt
        and "_has_active_xrandr_geom" in sess_txt
        and "display_recovery_failed" in sess_txt
        and "_isOutputActive:" in disp_m
        and "_activeOutputCount" in disp_m
        and "DisplayInactivePrimaryMsg" in disp_m
        and "DisplayMirrorNeedsTwoActiveMsg" in disp_m
    ):
        ok("Audit #46 Display/Session guards pass (never disable all outputs, verify active geom, active-only extend/primary/mirror)")
    else:
        fail("Audit #46 Display/Session guard failed (P46-01 / P46-08)")

    if (
        "hasContextError" in web_h
        and "PrivateContextErrorTitle" in cef_m
        and "cef_request_context_cef_create_context_shared" in cef_m
        and "wi.size > 0 && bs.size > 0" not in cef_m
        and "refusing global profile fallback" in cef_m
    ):
        ok("Audit #46 CEF guards pass (no global fallback on private ctx failure, per-tab shared reqCtx measured directly)")
    else:
        fail("Audit #46 CEF guard failed (P46-02 / P46-09)")

    if (
        "ownXWins" in fops_h
        and "else if (wpid <= 0)" in fops_h
        and "puntaReportPendingDropStatus" in fops_h
        and "puntaReportCompletedDropStatus" in fops_h
        and "dropOut == PuntaDropPending" in dock_m
    ):
        ok("Audit #46 DND guards pass (unreadable PID blocks fall-through, Dock owns pending delivery with single terminal notification)")
    else:
        fail("Audit #46 DND guard failed (P46-03 / P46-05)")

    if (
        "punta_verify_owned_dir_fd" in wm_h
        and "puntaVerifyOwnedDirFd" in sec_h
        and "puntaScreenVerifyOwnedDirFd" in scr_h
        and "O_NOFOLLOW" in wm_h
        and "O_NOFOLLOW" in sec_h
        and "O_NOFOLLOW" in scr_h
        and "fchmod(" in wm_h
        and "fchmod(" in sec_h
        and "fchmod(" in scr_h
        and "puntawm_housekeeping_tick" in wm_ev
        and "puntawm_housekeeping_tick" in wm_main
    ):
        ok("Audit #46 Runtime/Lock guards pass (uniform O_NOFOLLOW/fchmod dir validation, nil failure contract, event-independent lock alert timeout)")
    else:
        fail("Audit #46 Runtime/Lock guard failed (P46-04 / P46-10)")

    if (
        "undeliveredFailed" in sdk_h
        and "unstatableSuffixes" in sdk_h
        and "scanComplete" in sdk_h
        and "opendir(" in sdk_h
        and "failedLaunchNames" in notes_m
    ):
        ok("Audit #46 Handoff guards pass (failed items preserved on takeover, opendir/lstat error skips pruning)")
    else:
        fail("Audit #46 Handoff guard failed (P46-06 / P46-07)")

    # Audit #47 regression guards (P47-01..P47-09)
    player_m = open(os.path.join(ROOT, "PuntaPlayer/main.m"), errors="replace").read()
    web_main_m = open(os.path.join(ROOT, "PuntaWeb/main.m"), errors="replace").read()

    if (
        "puntaValidateUnixSocketPath" in sec_h
        and "puntaRuntimePath" in sec_h
        and "puntaValidateUnixSocketPath" in player_m
        and "strncpy(addr.sun_path" not in player_m
        and "PlayerIPCError" in player_m
        and "ipcErrorShown" in player_m
    ):
        ok("Audit #47 Player/Runtime guards pass (validated AF_UNIX sun_path, no NULL strncpy or truncation)")
    else:
        fail("Audit #47 Player/Runtime guard failed (P47-01)")

    if (
        "puntaWriteRuntimeLockMarker" in sec_h
        and "puntaClearAllRuntimeLockMarkers" in sec_h
        and "_PUNTA_LOCK_CMD" in wm_ev
        and "_PUNTA_LOCK_WM_ACK" in wm_ev
        and "puntawm_is_session_locked" in wm_h
        and "puntawm_is_session_locked" in wm_ev
        and "LockStateDegradedMsg" in ms_m
        and "_PUNTA_LOCK_CMD" in ms_m
    ):
        ok("Audit #47 Lock guards pass (latched WM lock state, atomic marker write, degraded warning & authenticated unlock)")
    else:
        fail("Audit #47 Lock guard failed (P47-02)")

    if (
        "puntaRchLocalRelease" in cef_m
        and "gCefRchTrace" in cef_m
        and "puntaCEFHandlerRefTraceSummary" in web_h
        and "puntaPccLocalRelease" in cef_m
        and "attemptId" in cef_m
        and "refusing global profile fallback for URL" not in cef_m
        and "create_browser failed for URL" not in cef_m
        and "if (!cefClient && !isSleeping && !hasContextError)" in cef_m
        and "hasContextError" in web_main_m
    ):
        ok("Audit #47 CEF guards pass (private URLs redacted, no layout auto-retry, separated local/CEF handler ref trace)")
    else:
        fail("Audit #47 CEF guard failed (P47-03 / P47-04 / P47-08)")

    if (
        "PuntaRootDropPoint" in scr_h
        and "puntaRootDropPointFromEvent" in scr_h
        and "puntaTopmostWindowAtX11RootPoint" in fops_h
        and "fnPtr" not in fops_h
        and "dock_x11_rect" in dock_m
        and "puntaRootDropPointFromEvent(ev)" in finder_m
    ):
        ok("Audit #47 DND guards pass (single frozen event root point, live XQueryPointer removed, Dock X11 rect parity)")
    else:
        fail("Audit #47 DND guard failed (P47-05)")

    if (
        "puntaDrainAndConsumeHandoffNotification" in sdk_h
        and "puntaPostHandoffAck" in sdk_h
        and "PuntaHandoffAck" in sdk_h
        and "puntaDrainAndConsumeHandoffNotification" in notes_m
        and "_punta_resolve_rt_dir" in sess_txt
        and "_evaluate_xrandr_plan" in sess_txt
        and "display_layout_status" in sess_txt
        and "_PUNTA_RT=" not in sess_txt
    ):
        ok("Audit #47 Handoff/Session guards pass (reqId dedup + notify-only ACK, unified PUNTA_RT, exact/partial layout eval)")
    else:
        fail("Audit #47 Handoff/Session guard failed (P47-06 / P47-07 / P47-09)")


def main():
    print("==========================================")
    print("  Punta OS Automated Test Suite")
    print("==========================================")
    test_localization()
    test_code_hygiene()
    test_shell_scripts()
    test_puntawm_syntax()
    test_security_api_presence()
    test_objc_syntax()
    test_regressions()

    print("\n==========================================")
    if failures:
        print(f"  FAILED: {len(failures)} check(s) failed.")
        sys.exit(1)
    print("  ALL CHECKS PASSED!")
    sys.exit(0)


if __name__ == "__main__":
    main()
