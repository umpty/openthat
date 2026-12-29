# Architecture

## Context

openthat is an application without a window of its own until its shortcut is pressed. It reads the folders with applications, the list of panes that comes with System Settings and the index of Spotlight. It talks to one server, the European Central Bank, and only after the user asked for exchange rates.

## Components

| Component | Responsible for | May depend on |
|---|---|---|
| `OpenthatCore` | Values and rules: how a name is compared, how well it fits, what was learned, the calculator with its units and rates, preferences, files for one user. No windows | Foundation |
| `OpenthatInterface` | `LineModel`, which knows what is typed, found and chosen, the line, the settings, and `Application`, which connects the parts | `OpenthatCore`, AppKit, SwiftUI |
| `OpenthatSystem` | The real applications, panes, files, symbols, rates, clipboard, shortcut and login item | `OpenthatInterface`, CoreServices, Carbon, ServiceManagement |
| `OpenthatApp` | The mark in the menu bar, and the start | All |

The interface reaches the system only through `Surroundings`, so every rule is tested with a Mac made for it.

## Concurrency

The main actor owns all state. Reading the disk, asking Spotlight and drawing symbols happen outside it and come back as values.

A key is answered in the same turn: programs, settings and the calculator are in memory. Files come later, 60 ms after the last key at the earliest, and always below what is there, so that nothing moves away under a finger. One question to Spotlight runs at a time, and only the last text waits for its turn.

At rest there is no timer and no watcher. The list of applications is read again each time the line opens, while the old one can be used already.

## Data

Everything is in `~/Library/Application Support/openthat`, a folder that only its user can open.

| What | Where | Format |
|---|---|---|
| Preferences | The defaults of `io.github.umpty.openthat` | One key for each preference. One that cannot be read falls back alone |
| What was chosen after which text | `choices.json` | At most 500 texts and 500 things, each with a weight that halves in 30 days |
| Copies | `clipboard/`, one file for each and `index.json` | Every form that is kept, at most 20 MB. The index has the first 4,000 characters, which is what is searched |
| Snippets | `snippets.json` | At most 2,000, each up to 100 KB |
| Exchange rates | `rates.json` | The rates of one day, and when they were fetched |

A file is replaced in one step. One that cannot be read is kept as `<name>.unreadable`.

## Flows

**A key.** The text is read as a calculation, and every name is compared with it: the same, the start, a word, the starts of several words, a part, letters in order, and one mistake. What was chosen before after this text, or after a longer or shorter one, adds to that. The best stands first and is chosen.

**The calculator.** It answers when the whole text is a calculation or a measure, and otherwise says nothing. Numbers are decimal and exact for 38 digits, and only roots, logarithms and angles are not. A single separator is the decimal point, unless it can only be a group in the country of the Mac.

**Exchange rates.** Without rates a calculation with money offers to get them. That is the consent for one address. Later ones are fetched when money is calculated with and they are older than 12 hours, at most every ten minutes. When that fails the old ones stay, with their day next to the answer.

**A copy.** macOS only has a number that goes up. It is looked at every 400 ms, and every second when nobody touched the Mac for 20 seconds. The marks of the copy are read first. When one says secret, or a program that is left out was in front at any moment since the last look, nothing else is read. When the number changed again while reading, what was read is thrown away.

**A deletion.** The index is written without the copy, then its file is removed. A file that cannot be removed is an error on the screen, and it is tried again at the next change. Files that no index knows are removed at every start and every hour.

**A keyword.** A listener beside other programs gets each key, never before them, so it cannot hold one up. After a match the keyword is erased with as many deletions, and the text is typed, or pasted when it has more than one line, because return would send it in many programs. The clipboard gets its contents back when macOS lets them be read.

**A window.** Accessibility gives the window with the keyboard in the program in front. Its new frame follows from its screen, each edge rounded by itself, so that two halves meet. The place from before the first change is remembered for each window, until it is moved by hand. Then the place where it was left counts.

**The shortcut.** It is registered with Carbon, the only public way that needs no permission. macOS refuses one that another program holds, and the settings open and say so.

## Threats

| Asset | Entry point | Trust boundary | Threat | Defence |
|---|---|---|---|---|
| The user, who opens what the line says | Names of files and applications | Whoever made the file | A name that turns its text around or hides its end | Such characters and line breaks are taken out before a name is shown, and the place of a file stands next to it |
| Files | The typed text | What is pasted into it | A text that changes the question to Spotlight | Signs with a meaning there are escaped. The first 200 characters count |
| The application | The typed text | What is pasted into it | A calculation without end | Limits on length, parts, depth, powers and factorials |
| The trust in an answer | The answer of the bank | The network | Wrong or endless rates | TLS, one host, 200 KB, and anything unexpected in the file means no rates |
| Passwords | The clipboard | Every program | Keeping one | The marks of nspasteboard.org, a list of password managers, programs that the user leaves out. A password copied from a program that is not on the list and does not mark it is kept |
| Passwords | Keys in other programs | Every program | Hearing one | Nothing is heard while macOS protects the keyboard, nothing is written into a password field, and only the last characters are in memory |
| Copies | `clipboard/` | Other users, backups | Reading them | A folder and files for one user, out of Time Machine and Spotlight. They are not encrypted beyond FileVault |
| What the user looks for | `choices.json` | Other users of the Mac | Reading it | A folder and files for one user |

Out of scope: a program that already runs as the same user.

## Constraints

macOS 15, 26 and 27, on Apple silicon and Intel. The live tests run on Apple silicon.

| Budget | Target | Measured by |
|---|---|---|
| From a key to a drawn line | under 20 ms for 99 of 100 | `SpeedTests` |
| From the first letter to the list, seen from outside | under 50 ms for 19 of 20 | `live/proof.swift` |
| From the shortcut to the line | under 100 ms for 19 of 20 | `live/main.swift` |
| Processor at rest | under 0.05 s in two minutes | `live/main.swift` |
| Memory at rest | under 60 MB, except on macOS 27 after a very large copy: the system keeps what was fetched until openthat ends, about 100 MB after large pictures and 300 MB after a text of 100 MB | `live/main.swift`, `live/repairs.swift` |
| Disk image | under 4 MB | `make bundle` |

## Design tokens

`Sources/OpenthatInterface/Theme.swift`.
