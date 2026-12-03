---
name: second-account-desktop-macos
description: Use when the user wants a second desktop AI app account on macOS running side by side with their main one, with its own profile, Dock icon, and optional CLI alias.
---

# Second account for a desktop app on macOS

Goal: a separate wrapper app (for example "Claude Work.app") that launches the original app with its own --user-data-dir, so sessions, history and MCP servers stay isolated. The original app is never modified or re-signed.

## Before starting
- Confirm /Applications/Claude.app exists (device_bash: `test -d /Applications/Claude.app`). If not, stop and tell the user to install the app first.
- Ask once for the profile folder (default `~/claude-work-profile`) and the wrapper name (default `Claude Work`), then use the answers.
- Request folder access once, only for what is needed (Desktop, home).

## Steps (device_bash)
1. `mkdir -p ~/claude-work-profile`.
2. Create ~/Desktop/<Name>.app with Contents/MacOS and Contents/Resources.
3. Write the launcher to Contents/MacOS/<NameWithoutSpaces> and `chmod +x` it:
   - If the first argument starts with `claude://`, exec the real binary with `--user-data-dir=$USER_DIR` and that argument.
   - Otherwise, if a process whose command line contains $USER_DIR is already running, bring its window to the front with osascript. If not, start the real binary in the background with `--user-data-dir=$USER_DIR "$@"`.
   - Real binary: /Applications/Claude.app/Contents/MacOS/Claude.
4. Write Contents/Info.plist with CFBundleExecutable, a unique CFBundleIdentifier (for example `com.local.<slug>.wrapper`), CFBundleName, CFBundlePackageType APPL, and CFBundleIconFile. Check it with `plutil -lint`.
5. Icon: if the user gives an image, build an .icns with `sips` and `iconutil`, put it in Contents/Resources, and set CFBundleIconFile. Otherwise copy the original icon from /Applications/Claude.app/Contents/Resources.
6. Verify the bundle structure and `plutil -lint`. Then ask the user to launch it.

## Needs explicit permission first (ask in chat, wait for yes)
- Moving the wrapper to /Applications, or pinning it to the Dock (editing com.apple.dock and restarting Dock).
- Appending an alias to ~/.zshrc. Show the exact line first.

## Never do
- Enter email codes, passwords, or any sign-in data. The user signs in inside the app: choose Continue with email and type the one-time code themselves. Google OAuth uses claude:// deep links and can land in the main app, so say so.
- Delete the profile folder or the original app. Replacing an old wrapper means moving it to the Trash, and only after confirmation.
- Dismiss macOS permission or security prompts for the user.

## Final report
Tell the user the wrapper path, the profile folder, what was skipped, and what is left for them (sign-in, and the Dock pin if not approved). Note that this is an unofficial workaround that may need a check after app updates.
