# Relay

A native macOS translator for reading and writing across apps.

<img src=".github/assets/relay.png" alt="Relay translating an English greeting into Hebrew with Copy and Replace buttons" width="576">

## Requirements

- macOS 26.4+
- Xcode or Command Line Tools with Swift 6.2+ and the macOS 26.4 SDK or later

## Installation

```sh
git clone https://github.com/milesrack/relay.git
cd relay
make install
open ~/Applications/Relay.app
```

Download languages for offline translation in **Relay → Settings → Languages**.

<details>
<summary>Additional languages</summary>

Relay uses Apple Translation by default, so some language pairs may require Apple Intelligence. On Apple silicon, Relay can use [Argos Translate](https://github.com/argosopentech/argos-translate) models instead for Danish, Finnish, Hebrew, Malay, Norwegian Bokmål, and Swedish.

As Argos models are unidirectional, you’ll need to download both directions to read and write in a given language. When translating between two non-English languages with Argos, Relay uses English as an intermediary, which may reduce accuracy.

To install the local runtime with [uv](https://docs.astral.sh/uv/), run the following from the repository root.

```sh
runtime="$HOME/Library/Application Support/Relay/translator"
uv venv --python 3.12 "$runtime"
uv pip install --python "$runtime/bin/python" --only-binary :all: -r Resources/requirements.txt
```

Once you’ve installed the runtime, restart Relay and the additional languages will be available to download in **Settings → Languages**.

</details>

## Usage

Grant Relay Accessibility access to read and replace text in other apps.

| Shortcut | Action |
| --- | --- |
| <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>R</kbd> | Read selected text in your preferred language |
| <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>W</kbd> | Translate a selection or the current draft |
| <kbd>⌘</kbd> <kbd>1–9</kbd> | Choose a language |
| <kbd>Return</kbd> | Replace, insert, or copy the translation |
| <kbd>Esc</kbd> | Close Relay’s panel |
