# Relay

A native macOS translator for reading and writing across apps.

<img src=".github/assets/relay.png" alt="Relay translating an English greeting into Hebrew with Copy and Replace buttons" width="576">

## Requirements

- macOS 26.4+
- Xcode or Xcode Command Line Tools (Swift 6.2+ and macOS 26.4 SDK or newer)
- [uv](https://docs.astral.sh/uv/getting-started/installation/) to set up offline translation

## Installation

```sh
git clone https://github.com/milesrack/relay.git
cd relay
make install
open ~/Applications/Relay.app
```

To install the [Argos Translate](https://github.com/argosopentech/argos-translate) runtime with [uv](https://docs.astral.sh/uv/), run the following from the repository root.

```sh
runtime="$HOME/Library/Application Support/Relay/translator"
uv venv --python 3.12 "$runtime"
uv pip install --python "$runtime/bin/python" --only-binary :all: -r Resources/requirements.txt
```

Once you’ve installed the runtime, restart Relay and languages will be available to download in **Settings → Languages**.

## Updating

To update an existing installation, quit Relay and run the following from the repository root before reopening the app.

```sh
git pull --ff-only && make update
```

## Usage

Grant Relay Accessibility access to read and replace text in other apps.

| Shortcut | Action |
| --- | --- |
| <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>R</kbd> | Read selected text or text under the pointer |
| <kbd>⌃</kbd> <kbd>⌥</kbd> <kbd>W</kbd> | Translate a selection or the current draft |
| <kbd>Return</kbd> | Replace, insert, or copy the translation |
| <kbd>Esc</kbd> | Close Relay’s panel |
