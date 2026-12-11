---
trigger: always_on
---

# OS7 Gemini: Global System API (`OS7Kit` & `OS7HAL`) Rule

Every foundational desktop, file-system, clipboard, dialog, and OS interaction feature MUST live in the shared `OS7Kit` / `OS7HAL` API (`OS7Kit/`) rather than being patched or duplicated inside individual apps like `OS7Finder/main.m`.

1. **No App-Local Patches for System Behavior**:
   - File operations (copy/move with progress, folder merge/conflict prompts, paste, duplicate, compress, trash/put-back, undo), standard Open/Save dialogs, crash logging, icon loading, and theme/menu helpers MUST be implemented in `OS7Kit/` (or `OS7Theme` / `OS7Icons`) and imported by all apps.
   - Never duplicate file-conflict, merge, clipboard, or drag-and-drop helpers inside a single app's `main.m`.
2. **Every App Uses `OS7Kit`**:
   - All `OS7*` applications (`OS7Finder`, `OS7Notes`, `OS7Preview`, `OS7Web`, `OS7Archive`, `OS7Player`, `OS7Settings`, etc.) MUST `#import "../OS7Kit/OS7Kit.h"` and use its shared APIs instead of custom one-off implementations.
3. **Update Once, Benefit Everywhere**:
   - When fixing or extending a system-level capability (e.g., folder merge, file conflict prompts, multi-item clipboard, crash logging), implement or update it in `OS7Kit/` so every application using the API inherits the fix automatically.
