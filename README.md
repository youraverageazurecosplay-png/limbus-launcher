# Limbus Launcher

An unofficial macOS launcher for Limbus Company running under PlayCover. Not affiliated with or endorsed by Project Moon.
No game files are included.

- Play, and install a newer IPA that you supply
- Move game data to an external drive
- Repair broken game data links
- News from Steam, installed and App Store versions, play time

Needs Apple silicon, macOS 14 or later and PlayCover.

## Build

    ./build.sh

## Publish the website

    ./build.sh
    ditto -c -k --keepParent "Limbus Launcher.app" site/public/LimbusLauncher.zip
    cd site && wrangler deploy
