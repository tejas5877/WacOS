# PRD: WacOS build-62 Update + Persistent Auto-Update

## Goal
Update WacOS to `renzyxx/WacOS` `build-62` (`db39716`) while keeping all custom patches (`seletor_janelas`, fullscreen game cursor/no-mouse-interruption, `menubar` focus/tray-on-release fix, `dock_previews` hover thumbnails) intact, and add an auto-update mechanism (`atualizacao_automatica=1` + persistent `tools/atualizar-github.ps1`) that automatically preserves and rebuilds all custom patches across future upstream updates.

## Tasks
- [x] Task 1: Rebase `tejas5877/WacOS` onto `renzyxx/WacOS` `build-62` (`db39716`), inspect `554f869` / any overlapping changes, and syntax-check all modified C++ files (`seletor.cpp`, `apps.cpp`, `menubar.cpp`, `dock.cpp`).
- [x] Task 2: Update `tools/atualizar-github.ps1` so upstream updates automatically rebase/rebuild/redeploy our custom `WacOSShell.exe` from `tejas5877/WacOS` and preserve `atualizar-github.ps1`, and enable `atualizacao_automatica=1` in `%APPDATA%\Shell\ajustes.txt`.
- [x] Task 3: Push to `tejas5877/WacOS`, build `WacOSShell.exe` via GitHub Actions, update local WacOS to `build-62`, deploy patched `WacOSShell.exe` + `atualizar-github.ps1`, restart via Task Scheduler, and verify live state.
