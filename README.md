# Heartbeat

The most over-the-top electronic music generator nobody asked for. Written in [Blood](https://blood-lang.org). Literally.

Say what you want to hear, pick a hook, and shape the song by asking. It works with the coding agent already on your Mac: Claude Code, Codex, OpenCode, or any other harness with a command line.

**[heartbeat.segfaulte.com](https://heartbeat.segfaulte.com)**

![A song playing in Heartbeat](docs/song.webp)

## Install

    curl -fsSL https://raw.githubusercontent.com/segfaulte/heartbeat/main/install.sh | bash

You need a Mac with Apple silicon, macOS 15 or later, and one of those agents. Choose it under Setup.

## Build from source

You need a Mac with Apple silicon, macOS 15 or later, and Apple's command line tools:

    xcode-select --install

Get the code and the compiler. `toolchain.sh` downloads [Blood](https://blood-lang.org) 0.0.23 (130 MB) into the project folder. Blood also keeps a cache of about 300 MB in `~/.cache/blood`, which you can delete at any time.

    git clone https://github.com/segfaulte/heartbeat.git
    cd heartbeat
    ./toolchain.sh

Build the app and open it:

    APP=build/Heartbeat.app ./make-app.sh
    open build/Heartbeat.app

After a change, run the tests, then build again:

    PATH="$PWD/.toolchain/bin:$PATH" BLOOD_TOOLCHAIN=local blood test

The [guide](docs/guide.md) covers every feature and how the code is laid out.

## License

[MIT](LICENSE)
