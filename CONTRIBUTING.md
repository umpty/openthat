# Contributing

This project follows the [umpty handbook](https://github.com/umpty/handbook). Read `process.md` there before the first change.

```sh
make check
```

runs the lint, tests and audit of CI. `make fmt` formats. A change is ready when `make check` passes.

`make bundle` puts the application and a disk image into `dist`.

## Requirements

- macOS with Xcode, for the version of Swift in `.swift-version` or newer
- make, curl, git, jq and openssl
- `make setup` installs the remaining tools

## Views

The tests draw every view without a screen. To look at them:

```sh
mkdir -p /tmp/views && OPENTHAT_PICTURES=/tmp/views swift test
```

## Live tests

`live/run.sh` installs the disk image and uses it with real keys and a real mouse. It takes over the screen, so it only runs on a worker of GitHub, in `live.yml`. Its pictures are an artifact of the run. Before a release, `soak.yml` uses the line for 30 minutes and fails when memory grows.

The time from a key to a drawn line, with the programs of the machine it runs on:

```sh
OPENTHAT_MEASURE=1 swift test -c release -Xswiftc -enable-testing --filter SpeedTests
```

## Deviations

- Coverage is 80 percent. The window on the screen, opening programs, Spotlight and the shortcut are a thin shell that `make check` cannot run on the machine of a person. The live tests cover them.
- There is no Xcode project and no App Sandbox. The reasons are in [docs/brief.md](docs/brief.md#deviations).
- `.github/platforms` has macOS only, because everything here builds on its frameworks.
- `release.yml` belongs to this project, because the one for Swift does not run `make bundle` and a release would have no disk image.
