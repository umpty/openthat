# Brief

| Field | Value |
|---|---|
| Size | application |
| Blueprint | [desktop-app.md](https://github.com/umpty/handbook/blob/main/blueprints/desktop-app.md) |
| Stack | swift |
| Owner | ssl |

## Problem

Opening something on a Mac takes a trip to the Dock, a folder or a search that mixes it with the web and with suggestions. The launchers that do it well have become platforms: an account, a shop with extensions, subscriptions and assistants around a line that should open Safari.

## Users

People who use a Mac all day with their hands on the keyboard, open the same thirty things again and again, and do not want what they type to leave the machine.

## Prior art

Judged from their manuals, pages, repositories and issues. None was run beside this one, so nothing here is said about their speed.

| Tool | Used or read | Gets right | Gets wrong | We take |
|---|---|---|---|---|
| Raycast | Read | The most complete one: search, calculator, clipboard, snippets and windows behind one shortcut. Learns what is chosen | An account, a shop and paid assistants around it. Closed. Its export with everything is encrypted, that of snippets and quick links is not | One shortcut for all of it, and its open exports |
| Alfred | Read | Quick, calm, works without an account | Clipboard, snippets and more are paid. Windows need work of others | How little it shows |
| Spotlight | Read | Always there, and its index is the best one for files | Mixes programs with the web, mail and suggestions. No way to leave out programs of macOS such as Stocks | Its index |
| SuperCmd 1.0.26 (MIT) | Read | Open, reads the export of Raycast, runs its extensions | A download of about 160 MB. Asks to watch all input for its shortcut. Assistants and dictation | Nothing |
| Vicinae 0.31 (GPL) | Read | Open, on several systems, much used | A download of 37 MB for macOS, where it is young. No code of it can be used here | Nothing |
| Maccy, Rectangle | Read | Each does one thing well: the clipboard, the windows | Two programs, two shortcuts to remember, two permissions | Their limits, as a scope |

## What makes this one worth using

1. It does what is used every day and nothing else: no account, no shop, no assistant, no update check. The only connection it ever opens is for exchange rates, after the user asked for them.
2. The answer is there with the key. The budget is 20 ms, and a test measures it.
3. It needs no permission to search.

## Stack

Swift, because it runs on macOS only and is a part of it: a panel over other programs, the shortcut, System Settings and Spotlight ([stack.md](https://github.com/umpty/handbook/blob/main/stack.md), step 1). No dependencies.

## Scope

In this order, each a slice that works by itself:

1. The line: applications, System Settings, files, the calculator with units and currencies, learning.
2. Clipboard history with search, without what a password manager marks.
3. Snippets.
4. Windows: halves, quarters, thirds, whole, the next screen, back.
5. Hiding applications from the results.

Later: quick links and own scripts as commands, and taking over the quick links and snippets that Raycast exported.

## Non goals

- Extensions of others, a shop, accounts, sync, assistants.
- An index of our own. Files come from Spotlight.
- The contents of files.

## Worst faults

| Fault | Test |
|---|---|
| A wrong answer of the calculator | `calculates`, `converts_measures`, `converts_money`, each against known values, and `never_shows_a_wrong_answer_for_thousands_of_sums` against Python on sums made by `tools/sums.py`, with functions, powers, factorials, very small and very large numbers |
| An answer for something that is none | `leaves_other_text_alone`, `a_date_or_a_telephone_number_is_no_sum`, and `three_numbers_with_a_minus_or_a_slash_are_a_sum` for the other way round |
| Old rates that look new | `renews_rates_after_a_day_and_keeps_the_old_ones_when_that_fails`. The day stands next to the answer |
| A connection nobody asked for | `asks_for_rates_only_when_they_are_wanted`, and `live/main.swift` looks for one |
| Rows that move while return is pressed | `programs_are_there_at_once_and_files_come_below` |
| A name that lies about a file | `makes_one_honest_line` |
| A password in the history | `never_keeps_what_is_marked_or_left_out`, `leaves_what_is_marked_or_from_a_program_that_is_left_out`, `takes_a_copy_back_when_its_mark_comes_after_the_text`, `reads_the_marks_again_after_the_contents`, and `live/main.swift` looks for one on the disk |
| A deleted copy that is still there | `what_is_deleted_is_gone_from_the_disk`, `deleting_never_leaves_its_text_behind`, `a_copy_that_is_pasted_is_no_new_copy`, `says_when_a_copy_is_gone_or_cannot_be_deleted` |
| A snippet inside another word | `a_sign_works_at_once_and_a_word_when_it_is_whole` |
| Keys that are remembered | `remembers_only_as_much_as_a_keyword_is_long` |
| A shortcut that silently does nothing | `the_shortcut_says_why_it_does_not_work`, `live/main.swift` with another program that holds it |
| Work at rest | `live/main.swift` |

## Updates

A new version is a disk image over the old one, as [desktop-app.md](https://github.com/umpty/handbook/blob/main/blueprints/desktop-app.md) says for programs without a certificate. The copy that is opened last ends the older one.

## Budgets

They are in [architecture.md](architecture.md#constraints).

## Entry points

They are in [architecture.md](architecture.md#threats).

## Deviations

- **No Xcode project.** Swift Package Manager builds the program, and `make bundle` puts it into an application. There is no store to satisfy, no real identity to sign with and no asset that needs Xcode.
- **No App Sandbox.** A launcher opens any program and any file, which the sandbox forbids.
- **Coverage of 80 percent** instead of 90. What needs a screen, a keyboard or the files of a person cannot run in `make check`. The live tests cover it.

## Done

- Every test under Worst faults passes, also the live ones on macOS 15, 26 and 27.
- The budgets are met on a worker of GitHub.
- Every view is right in light and dark, with the longest names and with none.
- Everything works with the keyboard alone.
