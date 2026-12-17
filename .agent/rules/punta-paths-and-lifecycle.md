# Punta OS: Independent OS Hierarchy & Lifecycle Rule

Linux is ONLY the underlying kernel/base layer. We are building our own operating system (**Punta OS**), and ALL Punta applications, themes, preference panes, fonts, icons, and install commands MUST strictly follow Punta's own paths and rules:

1. **Punta Directory Hierarchy (No Linux Path Leakage for Punta Assets)**:
   - Standard Linux/Debian system binaries and packages stay in their normal FHS locations untouched.
   - Core desktop shell daemons (`PuntaFinder`, `PuntaDock`, `PuntaMenuServer`, `PuntaGreeter`) live exclusively in `/Library/CoreServices/*.app`.
   - All user-facing applications (`Punta*` and third-party GNUstep apps) live exclusively in `/Applications/*.app`.
   - Never leave stale copies shadowing `/Applications` or `/Library/CoreServices`, and never delete symlink targets without checking `[ ! -L ... ]`.
   - ALL Punta system assets & settings live in `/Library/PreferencePanes`, `/Library/Themes`, `/Library/Wallpapers`, `/Library/Fonts`, `/Library/Icons`, `/Library/Preferences`, `/Library/Localization`, `/Library/SDK`, `/Volumes`, and user directories in `/Users`.
   - User-facing UI strings, menus, source identifiers, and docs MUST always use **Punta** / **Punta OS** branding (never any legacy prototype name).
2. **macOS-Style Window & App Lifecycle**:
   - Closing a window (`X` / `Ctrl+W`) genuinely closes and destroys that window — never hides it or fabricates `[Hidden]` entries.
   - Closing the last window keeps the app running until explicit `Quit` (`Ctrl+Q`); clicking the app in `PuntaDock` when 0 windows are open opens a new window (`actionNewWindow:`).
3. **Audit Before Coding**:
   - Always inspect existing code and check for root-cause bugs before proposing or applying edits.
