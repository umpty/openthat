<img src=".github/logo.svg" width="72" height="72" alt="">

# openthat

Opens applications, settings and files and calculates from one line, for macOS.

Not released yet.

## Install and update

Needs macOS 15 or newer. Open the disk image and drag openthat to Applications. To update, quit openthat first and do the same.

The application is not signed with an Apple certificate. When the disk image was downloaded with a browser, macOS refuses the first start: open System Settings, Privacy & Security, and click Open Anyway.

## Usage

Press ⌥Space in any program. A line opens, and the program in front stays in front. Type a part of a name and press return:

| Typed | Opens |
|---|---|
| `saf` | Safari |
| `vsc`, `code` or `vscode` | Visual Studio Code |
| `safrai` | Safari, one mistake is no problem |
| `displays` | That pane of System Settings, in your language or in English |
| `lease 2027` | A file with both words in its name, wherever it is in your home folder |

What you choose after a text comes first the next time.

A calculation has its answer in the line, and return copies it:

| Typed | Answer |
|---|---|
| `(12.5+3)*4` | 62 |
| `200+10%`, `15% of 80` | 220, 12 |
| `5 ft 11 in to cm` | 180.34 cm |
| `100 f in c` | 37.7778 °C |
| `1h 30min in s` | 5400 s |
| `255 in hex` | 0xFF |
| `249 usd in eur` | With the rate of the day |

| Keys | |
|---|---|
| ↑ ↓ or ⇥ | Choose |
| ↩ | Open, or copy the answer |
| ⌘↩ | Show in the Finder |
| ⌘C | Copy the answer |
| ⌘, | Settings |
| Escape or ⌥Space | Close |

### Clipboard history

It is off until you switch it on in Settings, Clipboard. Then type `clipboard` in the line, or choose a shortcut for it. The list is on the left, the copied text, picture or files on the right, and typing searches. Return pastes into the program in front, and ⌘⌫ deletes.

What a password manager marks as secret is never kept, and neither is anything copied while a known password manager or a program that you left out was in front. Copies are kept for 30 days unless you choose otherwise, at most 1,000 of them and 500 MB, in files that only your user can read and that Time Machine leaves out. A copy larger than 20 MB is not kept.

macOS asks whether openthat may read copies of other programs. Without that there is no history. Pasting needs Accessibility, which macOS asks for when you click Allow pasting. Until then return copies.

## Configuration

Type `openthat settings`, or press ⌘, in the line. There is another shortcut to choose, opening at login, the mark in the menu bar, and whether files and System Settings are searched. When another program or macOS has the shortcut, the settings say so.

Files are found by the index of Spotlight, so not in places that Spotlight leaves out, and not in your Library folder.

Searching needs no permission. openthat opens one network connection, and only after you chose `Get exchange rates`: it reads the daily rates of the European Central Bank, from then on again when you calculate with money and they are older than half a day. The day of the rates stands next to the answer. Settings removes them again.

What it learns stays in `~/Library/Application Support/openthat`, readable for your user only. Settings, Learned choices, Forget removes it.

## Development

```sh
make check
make bundle
```

See [CONTRIBUTING.md](CONTRIBUTING.md).

## License

[MIT](LICENSE)
