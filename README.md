# Gratis for Apple TV, iPhone and iPad

Gratis is a client for one self-hosted Jellyfin server. A Daylin Rockwood Brand.

This repository is a fork of [Swiftfin](https://github.com/jellyfin/Swiftfin), the Jellyfin client for Apple platforms. Jellyfin stays the server and owns accounts, libraries, transcoding and watch history. Gratis changes how the client looks and behaves: its own name, icon and colours, a server preset, a home page built from the server's rows with a banner of spotlight titles, and a Skip button for intros, recaps and credits.

Gratis is not made by, endorsed by or affiliated with the Jellyfin project or the Swiftfin team. Please do not report problems with this app to them.

## Where things are

- `GRATIS.md` records the upstream release this fork sits on, every upstream file Gratis has changed, and what was checked on a device and how.
- `CLAUDE.md` holds the build command and the rules for working in this repo.
- `Shared/Gratis` and `Swiftfin tvOS/Gratis` hold the code Gratis adds. Everything else is upstream's, with small hooks marked `// Gratis:`.

The Xcode project, targets and schemes keep upstream's names so that upstream releases can be merged.

## Build

Xcode 27.1 or newer. The Apple TV app is the scheme `Swiftfin tvOS`. The iPhone and iPad app is the scheme `Swiftfin`. The exact command is in `CLAUDE.md`.

The server address and the Apple developer team are not in this repository. They are read from `XcodeConfig/DevelopmentTeam.xcconfig`, which git ignores. Without it the app has no server preset and asks for a server.

## Licence and credit

Gratis is built on Swiftfin by the Jellyfin contributors and is under the same licence, the Mozilla Public License 2.0. See `LICENSE.md`. This repository is the source code of the app as the licence requires. The app credits Jellyfin and Swiftfin in Settings, About.
