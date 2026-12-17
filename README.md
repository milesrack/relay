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

Set up the offline [Argos Translate](https://github.com/argosopentech/argos-translate) runtime with [uv](https://docs.astral.sh/uv/):

```sh
runtime="$HOME/Library/Application Support/Relay/translator"
uv venv --python 3.12 "$runtime"
uv pip install --python "$runtime/bin/python" --only-binary :all: -r Resources/requirements.txt
```

Restart Relay, then download the packs you need in **Settings → Languages**. Relay does not require Apple Intelligence. Relay downloads the required reading and writing packs together. Translation between two non-English languages may go through English.

## Usage

Grant Relay Accessibility access to read and replace text in other apps.

| Shortcut | Action |
| --- | --- |
| <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>R</kbd> | Read selected text in your preferred language |
| <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>W</kbd> | Translate a selection or the current draft |
| <kbd>Return</kbd> | Replace, insert, or copy the translation |
| <kbd>Esc</kbd> | Close Relay’s panel |
