# OS7 Gemini: Independent OS Hierarchy & Lifecycle Rule

Linux is ONLY the underlying kernel/base layer. We are building our own operating system (**OS7 Gemini**), and ALL OS7 applications, themes, preference panes, fonts, icons, and install commands MUST strictly follow OS7's own paths and rules:

1. **OS7 Directory Hierarchy (No Linux Path Leakage for OS7 Assets)**:
   - Standard Linux/Debian system binaries and packages stay in their normal FHS locations untouched.
   - ALL OS7 Gemini applications (`OS7*`) live exclusively in `/Applications/*.app`.
   - When building/installing any `OS7*` app, ALWAYS install directly into `/Applications` (`make GNUSTEP_INSTALLATION_DOMAIN=LOCAL GNUSTEP_LOCAL_APPS=/Applications install`), never leave stale copies shadowing `/Applications`, and never delete symlink targets without checking `[ ! -L ... ]`.
   - ALL OS7 system assets & settings live in `/Library/PreferencePanes`, `/Library/Themes`, `/Library/Wallpapers`, `/Library/Fonts`, `/Library/Icons`, `/Library/Preferences`, `/System/...`, and user directories in `/Users`.
2. **macOS-Style Window & App Lifecycle**:
   - Closing a window (`X` / `Ctrl+W`) genuinely closes and destroys that window — never hides it or fabricates `[Hidden]` entries.
   - Closing the last window keeps the app running until explicit `Quit` (`Ctrl+Q`); clicking the app in `OS7Dock` when 0 windows are open opens a new window (`actionNewWindow:`).
3. **Audit Before Coding**:
   - Always inspect existing code and check for root-cause bugs before proposing or applying edits.
