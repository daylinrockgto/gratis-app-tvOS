# Gratis for Apple platforms

This repo is the Gratis app for Apple TV, iPhone and iPad. It is a fork of `jellyfin/Swiftfin`. Upstream's own agent rules are imported here. @AGENTS.md

Read `GRATIS.md` first. It records the upstream release this fork sits on and every upstream file Gratis has changed.

## What this app is

Gratis is a branded client for one self-hosted Jellyfin server. Jellyfin stays the server and owns accounts, libraries, transcoding and watch history. This app changes how the client looks and behaves. It never replaces Jellyfin features with its own back end.

## Current focus

The Apple TV app, scheme `Swiftfin tvOS`. The ordered plan is `docs/TVOS-ROADMAP.md` in the hub repo `daylinrockgto/gratis`. iPhone and iPad use scheme `Swiftfin` and come after tvOS ships.

## Layout

- `Shared/` is code both apps use. Theme, networking, view models and most views.
- `Swiftfin tvOS/` is the Apple TV app.
- `Swiftfin/` is the iPhone and iPad app.
- `XcodeConfig/` holds build settings. `DevelopmentTeam.xcconfig` is local and ignored by git.
- `Translations/` holds strings. New user facing strings go in `en.lproj`.

## Build

Use Xcode 27.1 or a newer 27 release. Check with `xcodebuild -version`.

This is the exact command that built the `Swiftfin tvOS` scheme on this Mac with Xcode 27.2 on 2026-12-02.

```sh
xcodebuild -project Swiftfin.xcodeproj -scheme "Swiftfin tvOS" \
  -configuration Debug \
  -destination "platform=tvOS Simulator,name=Apple TV 4K (4th generation)" \
  -derivedDataPath ~/Developer/gratis-derived \
  -skipMacroValidation -skipPackagePluginValidation build
```

- Keep `-derivedDataPath ~/Developer/gratis-derived` so builds stay incremental. The built app is `~/Developer/gratis-derived/Build/Products/Debug-appletvsimulator/Swiftfin.app`.
- `-skipMacroValidation` and `-skipPackagePluginValidation` are required from the command line because the project uses Swift macros and package plugins.
- Run `brew bundle --file Brewfile` once on a new machine. It installs SwiftFormat and SwiftLint, which the build runs.
- If packages fail to resolve, clear the Swift package cache and try again before changing anything.

## Run and look

```sh
xcrun simctl boot "<device name>"
xcrun simctl install booted <path to the built .app>
xcrun simctl launch booted com.daylinrockwood.gratis
xcrun simctl io booted screenshot /tmp/gratis.png
```

Take a screenshot and read it after every visible change. Do not describe a screen you have not looked at.

## Device checks

Daylin decided on 2026-12-03 that there are no more in person checks. Claude runs every check on the real Apple TV itself, from the Mac. This replaces every older line in `GRATIS.md` and the hub that says a check needs a person.

- Send presses along a path that goes through the tvOS focus engine, the way the remote does. The debug remote in `GratisDebugRemote.swift` skips the focus engine, so a press from it is not a remote press and cannot close a check about focus.
- Pairing files, credentials, device ids and the scripts that drive the Apple TV stay in the private tools folder outside every repo.
- Where a check asked for the TV's or the receiver's own display, such as a Dolby Vision badge, Atmos or 7.1, the result is what tvOS reports it is sending.
- Where a check asked for judgment, measure it and record the number: start waits, dropped frames, sync, launch time, memory.
- Change a tvOS setting only when a check names it, and put it back exactly as it was. Change no other tvOS setting.
- Leave the Apple TV on the Gratis home page with nothing playing.
- Use the Apple TV only when Daylin has said it is free.

## Check before committing

```sh
swiftformat .
swiftlint
```

Both must pass. Then build the `Swiftfin tvOS` scheme. If the change touched `Shared/`, build the `Swiftfin` scheme too.

## Rules for changing upstream code

- Put new Gratis code in new files. Prefer a `Gratis` folder inside the target that needs it.
- Edit an upstream file only where a hook is needed and keep the edit small.
- Add every upstream file you touch to the table in `GRATIS.md` with one line on why.
- Do not rename the Xcode project, targets, schemes or top level folders. Change the display name, the bundle identifier and the artwork.
- Keep the licence header on every file. New files get the same header.
- Keep the credit to Jellyfin and Swiftfin in settings. Never use their names or logos as this app's name, icon or artwork.

## Brand

- Acid `#C8FF00` is the only accent. Ink `#080A08` is the background.
- Anything drawn on acid uses ink. White on acid is unreadable.
- The app name is Gratis. The maker line is `A Daylin Rockwood Brand`.
- Bundle identifier `com.daylinrockwood.gratis` on every Apple platform.
- Source artwork comes from Daylin. Do not redraw the logo.

Full brand rules are in `docs/BRAND.md` in the hub repo.

## Git

- `origin` is this repo. `upstream` is `jellyfin/Swiftfin` and its push address is disabled.
- `main` is the Gratis app. Work on a short branch and merge when the tvOS build runs.
- To take an upstream release, fetch upstream tags, merge the new tag on a branch, resolve, build both schemes and update `GRATIS.md`.
- Never open a pull request or an issue against upstream. Never push to upstream.
- GitHub Actions is turned off for this repo because upstream's workflows need runners this account does not have. Leave it off.

## Never commit

This repo is public. Never commit a Team ID, a certificate, a provisioning profile, an App Store Connect key, a password, a server address, a private IP or a person's name. Those belong in `CLAUDE.local.md` and `XcodeConfig/DevelopmentTeam.xcconfig`, which git ignores. Run `git status` and read the diff before every commit.

## Needs Daylin's go ahead in the session

- Any upload to TestFlight or App Store Connect.
- Creating or changing anything in the Apple developer account.
- Anything that changes the Gratis server.
- Force pushing or rewriting history on `main`.

## Reporting

Say what you built, what you ran and what you saw. If something was not verified on a device or in the Simulator, say so. Do not use em dashes in docs, comments or commit messages.

Label every device result with where it came from: a screen capture, the player's own report, or what tvOS reports. Say which kind of press was used, a real remote press or the debug remote. Never describe something as seen or heard by a person unless a person said so. List separately what no tool here can know: the TV's own badge, the receiver's display, and how anything looks or sounds to a person.
