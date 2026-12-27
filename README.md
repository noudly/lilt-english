# Lilt English

English · [简体中文](README.zh-CN.md)

**Offline English word completion for macOS.** Lilt puts a small candidate bar under the word you're typing. Press **Space** to accept the highlighted word, add a space and close the bar in one keystroke.

![Typing I would li highlights like. Pressing Space commits I would like and closes the candidate bar.](Docs/completion.svg)

Type `I would` and press Space. The bar stays out of the way until you type again. Enter `li` and Lilt uses the previous words to rank `like` first. Press Space once to accept it. No extra arrow key, no chain of suggested words.

## Try it without installing

Build on a Mac with the Xcode Command Line Tools, a macOS 26 or newer SDK, Swift and Python 3. The deployment target is macOS 14. All dictionaries are included.

```sh
git clone https://github.com/noudly/lilt-english.git
cd lilt-english
bash build.command
open "dist/Lilt Preview 0.4.app"
```

The preview handles typing only in its own window. Click an example to start over, then try the following keys.

| Try | Result |
| --- | --- |
| `hel` → Space | Completes **Hello** and leaves a trailing space. |
| `teh` → Space → Backspace | Corrects to **The**, then restores **Teh**. |
| `electrical eng` → Space | Completes **Electrical engineering**. |
| `hel` → Space twice → `w` | Starts a new sentence with **Hello. W** |
| `hel` → `+` → `+` → `-` → `-` | Expands the list, pages forward, goes back and collapses it. |

## Install the input source

1. Keep an existing keyboard such as U.S. or ABC available. Run `bash Install.command` from the project directory after building. It verifies the signature and copies only `Lilt English.app` into `~/Library/Input Methods/`. It leaves any existing copy untouched.
2. In **System Settings → Keyboard → Text Input → Edit → +**, search for **Lilt English** and add it under English. If it is missing, save your work and sign out and back in.
3. Select **Lilt English** from the input menu. Use its menu to toggle completions, auto-capitalization, smart correction, double-space periods and number keys.

The apps use local ad hoc signatures and are not notarized by Apple. If macOS blocks a downloaded build, check the source and build locally. The standalone preview and the input source use the same engine.

To remove Lilt, switch to another keyboard, remove Lilt from Input Sources and move `~/Library/Input Methods/Lilt English.app` to the Trash. If macOS says the app is in use, sign out and back in first.

## Keyboard guide

| Key | While typing |
| --- | --- |
| Space | Accept the highlighted choice. With no highlight, keep the current spelling. |
| Space twice | Within 450 ms, replace the first space with a period and a space after an eligible word. |
| Backspace | Immediately undo a completion, correction or double-space period. |
| Esc | Collapse an expanded list, then commit the original keystrokes. |
| + or = / − | Expand or page forward / go back or collapse. |
| ← / → | Move between candidates. Use ↑ / ↓ to move between expanded rows. |
| 1–9 | Choose a numbered candidate when number keys are enabled. |
| Tab | Commit the current spelling and let the host handle Tab. |

## Privacy and limits

Lilt runs locally. It makes no network requests and keeps no keystroke history. The input source can ask the host for up to 96 UTF-16 units before the cursor to rank completions and detect sentence boundaries. Undo and double-space check the text they would replace. Only the five preferences are saved by Lilt.

Suggestions use word frequencies, adjacent-word counts, a small set of phrases and spelling heuristics. Names, abbreviations and code can still be misread. Some terminals bypass composition. Editors that withhold text or caret position can limit correction, undo or panel placement. The double-space shortcut uses punctuation and timing, not sentence meaning.

## Build and test

`bash build.command` packs 82,879 words and 242,342 word pairs, runs 477 checks and a local lookup benchmark, then builds and signs both apps for the host architecture. Building does not install either app.

- [Sources/Core](Sources/Core) contains the dictionary, ranking, correction and key handling.
- [Sources/Mac](Sources/Mac) provides the shared AppKit panel and editor integration. It uses `NSGlassEffectView` on macOS 26 and later, with `NSVisualEffectView` on earlier systems.
- [Sources/IME](Sources/IME) implements the InputMethodKit server. [Sources/Preview](Sources/Preview) is the standalone test window.
- [Tests](Tests) covers typing, selection, undo, sentence boundaries and repeated spaces.

## Dictionary credits

The frequency tables come from [SymSpell](https://github.com/wolfgarbe/SymSpell) by Wolf Garbe, including data derived from Google Books Ngrams and SCOWL. See [attribution and changes](Licenses/Attribution.txt), the [SymSpell notice](Licenses/SymSpell.txt) and the [SCOWL notice](Licenses/SCOWL.txt). These notices cover the third-party data.
