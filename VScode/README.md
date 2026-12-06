# VS Code user configuration

This folder is a portable setup for the default VS Code user profile.
`settings.json` is the portable copy of the active user settings. A background
task copies edits from VS Code into this file, so they can be committed with
the repository. When repository settings change, run `.\install.ps1` again to
apply them to the active profile.

`extensions.txt` lists installed extension IDs. The scheduled task
`Settings-Track-VSCode-Extensions` starts `watch-extensions.ps1` at sign-in.
It checks for settings changes every five seconds and refreshes the extension
list every five minutes. On another machine, `install.ps1` applies the
settings, installs the listed extensions, and configures the watcher.
Extension packages themselves are not stored here; the IDs install their
latest published versions.

The watcher does not overwrite repository settings just because the active
profile differs (for example, after a Git pull). Run `.\install.ps1` to apply
repository settings to the active profile; a pre-existing settings file is
backed up first.

## Restore on another Windows machine

1. Install VS Code and Git, then clone this repository.
2. Open PowerShell in the cloned repository's `VScode` folder.
3. Run `.\install.ps1`.
4. Commit and push changes to `settings.json` and `extensions.txt` to keep the
   setup current.

The script backs up an existing VS Code `settings.json` before applying the
repository copy. Do not put credentials or other secrets in the tracked
settings file.

The watcher log is written outside the repository to
`%LOCALAPPDATA%\Settings-VScode\watcher.log`.
