# Ultimatum U4

A native macOS modernization of **Ultima IV: Quest of the Avatar**, built on
the [xu4](https://xu4.sourceforge.net/) engine (via its SDL2 fork). Its focus
is **automated journaling**: the game keeps your notes, conversation history,
discovered clues and quest overview for you, without spoiling anything you
haven't found yourself.

It also adds a few changes for new players, such as in-world hints for how to
reach the mainland by moongate when you start on an island.

See [docs/GOALS.md](docs/GOALS.md) for the project's direction.

## Requirements

- macOS 14+ on Apple Silicon, with Xcode Command Line Tools
- SDL2: `brew install sdl2`
- Your own copy of the Ultima IV DOS data. **No game data is included.**

## Build and run

Put your Ultima IV data in `ultima4/` (gitignored), then:

```sh
make -f macos/Makefile.macos -j8
open macos/build/UltimatumU4.app
```

See [macos/README.md](macos/README.md) for the optional VGA Upgrade, FM Towns
intro art, runtime file locations and keyboard shortcuts.

## License

GPL-2.0-or-later, as a derivative of xu4. See [LICENSE](LICENSE) and
[NOTICE](NOTICE) for details and third-party credits.

Ultima IV is a trademark of its owners. This is an unofficial fan modification
and is not affiliated with or endorsed by them.
