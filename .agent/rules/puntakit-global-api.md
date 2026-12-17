---
trigger: always_on
---

# Punta OS: Global System API (`PuntaKit` & `PuntaHAL`) Rule

Every foundational desktop, file-system, clipboard, dialog, and OS interaction feature MUST live in the shared `PuntaKit` / `PuntaHAL` API (`PuntaKit/`) rather than being patched or duplicated inside individual apps like `PuntaFinder/main.m`.

1. **No App-Local Patches for System Behavior**:
   - File operations (copy/move with progress, folder merge/conflict prompts, paste, duplicate, compress, trash/put-back, undo), standard Open/Save dialogs, crash logging, icon loading, and theme/menu helpers MUST be implemented in `PuntaKit/` (or `PuntaTheme` / `PuntaIcons`) and imported by all apps.
   - Never duplicate file-conflict, merge, clipboard, or drag-and-drop helpers inside a single app's `main.m`.
2. **Every App Uses `PuntaKit`**:
   - All `Punta*` applications (`PuntaFinder`, `PuntaNotes`, `PuntaPreview`, `PuntaWeb`, `PuntaArchive`, `PuntaPlayer`, `PuntaSettings`, etc.) MUST `#import "../PuntaKit/PuntaKit.h"` and use its shared APIs instead of custom one-off implementations.
3. **Update Once, Benefit Everywhere**:
   - When fixing or extending a system-level capability (e.g., folder merge, file conflict prompts, multi-item clipboard, crash logging), implement or update it in `PuntaKit/` so every application using the API inherits the fix automatically.
