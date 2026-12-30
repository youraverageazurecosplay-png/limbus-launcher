# Limbusintosh

An unofficial macOS launcher for Limbus Company running under PlayCover. Not affiliated with or endorsed by Project Moon.
No game files are included.

Built apps include an unmodified copy of [PlayCover 3.1.0](https://github.com/PlayCover/PlayCover/tree/3.1.0) (GPLv3).

- Play, and install a newer IPA that you supply
- Move game data to an external drive
- Repair broken game data links
- News from Steam, installed and App Store versions, play time

Needs Apple silicon and macOS 14 or later. Building needs PlayCover in Applications.

Help and bug reports: [Discord](https://discord.gg/QHBSNzDM5d). The bot that runs it is in `bot/`.

## Build

    ./build.sh

## Release an update

Raise the version number in build.sh, then:

    ./release.sh
    cd site && wrangler deploy

Installed launchers (1.1 and later) see the new version at launch, or from Check for Updates.

The website offers the DMG; installed launchers update from the zip. Pushing a tag such as `v1.1` makes a GitHub release with both.

## License

Apache 2.0. If you share this or build on it, keep [NOTICE](NOTICE) and credit youraverageazurecosplay-png.
