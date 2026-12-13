# super+backslash

An [Omarchy](https://omarchy.org) shell overlay plugin (`victorarocha.super-backslash`) that provides a centered command bar for quick translation, improving selected or entered text, and chatting with your default Omarchy AI agent.

![super+backslash overlay](images/screenshot.jpg)

## Features

- **Translate (`tr <text>`)**: Translate text through LibreTranslate, Google Cloud Translation, or DeepL (`bin/translate.py`). Cycle target languages with `Tab` and source languages with `Shift+Tab`. Choose the provider and API key(s) in settings.
- **Calculate (`c <math>`)**: Evaluate arithmetic and math function expressions safely (`bin/calc.py`), supporting `+`, `-`, `*`, `/`, `//`, `%`, `^`/`**`, constants (`pi`, `e`, `tau`, `phi`, `inf`), and functions (`sqrt`, `sin`, `cos`, `tan`, `log`, `ln`, `log10`, `log2`, `exp`, `factorial`, `gcd`, `lcm`, `abs`, `round`, `floor`, `ceil`, etc.).
- **Improve Text (`itt [text]`)**: Polish grammar, clarity, and flow using your default Omarchy agent. Run `itt` with inline text, or run `itt` alone to improve your current primary selection or clipboard contents.
- **Quick Agent Chat**: Type any prompt and press `Enter` or `Tab` to start a multi-turn conversation with your default Omarchy agent (`omarchy-default-agent`, falling back to `grok`). Renders Markdown blocks with copyable code cards.
- **In-Overlay Settings (`Ctrl+,`)**: Configure default source/target languages, language cycle lists, translate provider (`libretranslate`, `google`, or `deepl`), API keys, and the custom `itt` prompt. Settings are persisted to `~/.config/omarchy/shell.json`.
- **Theme-Aware**: Follows the active Omarchy theme and typography live.

## Requirements

- Omarchy shell (Quickshell)
- `python3` (used by `bin/translate.py` and `bin/save-settings.py`)
- `wl-clipboard` (`wl-paste` and `wl-copy`) for selection capture and clipboard copy
- A supported CLI agent for `itt` and Quick Chat (`grok`, `claude`, `codex`, `opencode`, `pi`, or any CLI returned by `omarchy-default-agent` supporting `-p`)

## Installation

1. Copy or symlink this repository into your Omarchy plugins directory:

   ```bash
   ln -s /path/to/super-backslash ~/.config/omarchy/plugins/victorarocha.super-backslash
   ```

2. Ensure the helper scripts are executable:

   ```bash
   chmod +x ~/.config/omarchy/plugins/victorarocha.super-backslash/bin/*
   ```

3. Register the plugin in `~/.config/omarchy/shell.json` under `"plugins"` (or open the overlay and save settings once to create the entry automatically):

   ```json
   {
     "id": "victorarocha.super-backslash"
   }
   ```

4. Bind a shortcut (for example `Super + \`) in your Hyprland config to toggle the `victorarocha.super-backslash` overlay.

## Usage & Shortcuts

| Action | Input / Shortcut |
| --- | --- |
| Translate text | `tr <text>` then `Enter` |
| Cycle target language (in `tr` mode) | `Tab` |
| Cycle source language (in `tr` mode) | `Shift+Tab` |
| Evaluate arithmetic / math functions | `c <expression>` then `Enter` |
| Improve primary selection / clipboard | `itt` then `Enter` |
| Improve entered text | `itt <text>` then `Enter` |
| Paste improved `itt` text into previous window | `Ctrl+Enter` |
| Ask default agent / send follow-up | `<prompt>` then `Enter` or `Tab` |
| Copy current result or last agent reply | `Ctrl+C` (when no input text is selected) |
| Open settings | `Ctrl+,` or click the gear icon |
| Clear input / reset view / close overlay | `Esc` |

## Configuration

Settings are stored under the `victorarocha.super-backslash` entry in `~/.config/omarchy/shell.json`:

| Key | Type | Default | Description |
| --- | --- | --- | --- |
| `translateFrom` | `string` | `"auto"` | Default source language code |
| `translateTo` | `string` | `"es"` | Default target language code |
| `translateFromLanguages` | `string[]` | `["auto", "en", "es", "fr", "de", "pt", "it", "ja", "zh-Hans"]` | Languages cycled with `Shift+Tab` |
| `translateToLanguages` | `string[]` | `["es", "en", "fr", "de", "pt", "it", "ja", "zh-Hans"]` | Languages cycled with `Tab` |
| `translateProvider` | `string` | `"libretranslate"` | Translation backend: `libretranslate`, `google`, or `deepl` |
| `translateApiKey` | `string` | `""` | LibreTranslate API key. `LIBRETRANSLATE_API_KEY` is used when this is empty |
| `googleTranslateApiKey` | `string` | `""` | Google Cloud Translation API key. `GOOGLE_TRANSLATE_API_KEY` is used when this is empty |
| `deeplApiKey` | `string` | `""` | DeepL API key. `DEEPL_API_KEY` is used when this is empty. Free keys (`:fx`) use `api-free.deepl.com` |
| `ittPrompt` | `string` | Built-in writing improvement prompt | System instruction prepended to `itt` requests |

## Project Structure

```text
.
├── manifest.json          # Omarchy plugin metadata and overlay entry point
├── QuickBar.qml           # Main overlay UI, modes, shortcuts, and settings view
├── MarkdownBlocks.js      # Safe Markdown-to-RichText block parser for agent replies
├── i18n/
│   └── en.json            # UI strings
└── bin/
    ├── ask-agent.sh       # Dispatches prompts to the default Omarchy agent
    ├── calc.py            # Safe AST-based arithmetic and math function evaluator
    ├── translate.py       # LibreTranslate / Google Cloud Translation / DeepL helper
    └── save-settings.py   # Persists plugin settings into ~/.config/omarchy/shell.json
```
