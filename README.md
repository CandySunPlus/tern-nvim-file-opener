# Tern Neovim File Opener

Open local text files in Neovim without leaving the current Tern tab.

- **Single-click** in Files keeps Tern's built-in preview.
- **Double-click** dismisses the matching unmodified preview and opens Neovim in a right-side split. Opening a file from the command palette also uses Neovim.
- Further opens in the same tab go to the same plugin-started Neovim pane. Files get separate listed buffers (`:ls`); reopening a file reuses its buffer. Unsaved changes are not written or discarded.
- Remote files, common binary/media formats, and `tern open --wait` keep Tern's normal behavior.

## Install

Tested on macOS with Tern 0.9.54 and Neovim 0.13.0. macOS and a local Neovim installation are required. Windows, Linux, iOS, web, and remote hosts are not supported by this release.

```sh
tern plugin install github.com/CandySunPlus/tern-nvim-file-opener
```

If replacing an earlier copy of the same plugin, append `--force`. To uninstall:

```sh
tern plugin remove nvim-file-opener
```

Neovim is discovered via the desktop app's PATH, common Homebrew paths, and the default Bob location. To use another binary, set `TERN_NVIM` to its absolute path in the environment that launches Tern. If no binary is found, regular file opening is left alone.

Reuse is per Tern tab, for editors opened by the current plugin instance. It does not adopt a manually launched Neovim, or one left open when the plugin is reloaded. Save your work before manually closing an editor. Communication uses a private local Unix socket, not a network listener.
