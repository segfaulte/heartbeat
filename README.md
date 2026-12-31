# Heartbeat

An AI-first dance music workstation for the Mac. Say what you want to hear, pick a hook, and shape the song by asking.

It works with the coding agent already on your Mac: Claude Code, Codex, OpenCode, or any other harness with a command line. You use your own account, so there is no Heartbeat account or API key to set up.

![A song playing in Heartbeat](docs/song.webp)

## Install

    curl -fsSL https://raw.githubusercontent.com/segfaulte/heartbeat/main/install.sh | bash

You need a Mac with Apple silicon, macOS 15 or later, and one of those agents. Choose it under Setup.

## Pick a hook and a lead

![Four hooks and four leads to choose from](docs/hooks.webp)

## Choose how it unfolds

![Six arrangements, drawn by how strong the song is](docs/arrange.webp)

## Play effects live

![Recording effects, each on its own track](docs/live.webp)

## Make it yours

![The Blood theme](docs/blood.webp)

## Build from source

    git clone https://github.com/segfaulte/heartbeat.git && cd heartbeat
    ./toolchain.sh && ./make-app.sh
    open build/Seahawk.app

Written in [Blood](https://blood-lang.org), with Metal shaders. The [guide](docs/guide.md) covers every feature and how the code is laid out.

## License

[MIT](LICENSE)
