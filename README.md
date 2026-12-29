<img src=".github/logo.svg" width="72" height="72" alt="">

# openthat

Opens applications, settings and files from one line, calculates, keeps a clipboard history and snippets, and arranges windows, for macOS.

Not released yet.

## Install and update

Needs macOS 15 or newer. Open the disk image and drag openthat to Applications. To update, quit openthat first and do the same.

The application is not signed with an Apple certificate. When the disk image was downloaded with a browser, macOS refuses the first start: open System Settings, Privacy & Security, and click Open Anyway. For the same reason macOS takes an update for another program: when you gave openthat Accessibility, remove it from that list with the minus button after an update, and allow it again.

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

What is not certainly a calculation gets no answer: dates, telephone numbers, and numbers that are too large or too small to be right.

| Keys | |
|---|---|
| ↑ ↓ or ⇥ | Choose |
| ↩ | Open, or copy the answer |
| ⌘↩ | Show in the Finder |
| ⌘⌫ | Never find this application or pane again |
| ⌘C | Copy the answer |
| ⌘, | Settings |
| Escape or ⌥Space | Close |

### Clipboard history

It is off until you switch it on in Settings, Clipboard. Then type `clipboard` in the line, or choose a shortcut for it. The list is on the left, the copied text, picture or files on the right, and typing searches. Return pastes into the program in front, and ⌘⌫ deletes.

What a password manager marks as secret is never kept, and neither is anything copied while a known password manager or a program that you left out was in front. Copies are kept for 30 days unless you choose otherwise, at most 1,000 of them and 500 MB, in files that only your user can read and that Time Machine leaves out. A copy larger than 20 MB is not kept. On macOS 27 the memory of the largest copy that was looked at stays in use until openthat ends: about 100 MB after large pictures, about 300 MB after a text of 100 MB, even when it is not kept. On macOS 15 it is given back at the next copy.

macOS can keep a program from reading what others copied, in System Settings, Privacy & Security. Settings, Clipboard says so when that is the case, and then there is no history. Pasting needs Accessibility, which macOS asks for when you click Allow pasting. Until then return copies.

### Snippets

Settings, Snippets keeps texts with a keyword. Typed in the line, a snippet goes into the program in front. With Expand while typing, its keyword becomes the text in every program. One that starts with a sign, such as `;ad`, does so at once. One that starts with a letter waits for the space or the sign behind it, so that it never cuts a longer word.

| In a text | Becomes |
|---|---|
| `{date}`, `{time}`, `{datetime}`, `{day}` | Now, as your Mac writes it |
| `{date format="yyyy-MM-dd" offset="+3d"}` | In three days, as 2026-12-31. `m` `h` `d` `w` `M` `y` |
| `{clipboard}` | The text on the clipboard, when macOS lets it through |
| `{cursor}` | Where the cursor ends |
| `{uuid}` | A new identifier |

Keys are never recorded: openthat remembers the last characters up to the length of your longest keyword, in memory, and forgets them at a click, an arrow, return or another program. It hears nothing in password fields. It needs Accessibility.

### Windows

`left half`, `top right quarter`, `middle third`, `whole screen`, `next screen` and the like in the line put the window in front there. `back where it was` returns it to the place it had before the first of them. Settings, Windows has a shortcut for each, and `Use common ones` sets ⌃⌥ with an arrow and so on. This needs Accessibility, and macOS asks for it the first time. A window that fills its screen by itself stays there, and some programs do not take every size.

## Configuration

Settings, Results has every application and pane with a switch, those of macOS such as Stocks too. What is off is never found. ⌘⌫ in the line switches one off.

Type `openthat settings`, or press ⌘, in the line. There is another shortcut to choose, opening at login, the mark in the menu bar, and whether files and System Settings are searched. When another program or macOS has the shortcut, the settings say so.

Files are found by the index of Spotlight, so not in places that Spotlight leaves out, not in your Library folder and not in hidden folders.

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
