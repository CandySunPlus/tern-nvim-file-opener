# Tern Neovim File Opener

Open text files in Neovim without leaving the current Tern tab, including files on a supported Tern remote Host.

- **Default opening stays in Tern.** Single-click, double-click, and Open File in the command palette keep the built-in behavior, including the editor’s Vim mode and LSP.
- To open a text file in Neovim, right-click it in Files and choose **Open with Neovim**. The same option appears in a built-in file block’s **⋯** menu.
- Further opens in the same tab go to the same plugin-started Neovim pane. Files get separate listed buffers (`:ls`); reopening a file reuses its buffer. Unsaved changes are not written or discarded.
- The menu requires this plugin to be active on the file’s Host. Common binary/media formats are rejected by the Neovim action; use the built-in viewer for them. Windows-local paths continue to use Tern’s built-in editor.

## Install

Version 0.5.0 and later require Tern 1.0.1 or later on the desktop and each remote Host. Older versions reject the new [`[icons]` manifest table](https://github.com/stencil-hq/tern/blob/v1.0.1/docs/src/reference/manifest.md#icons). If you need an older Tern, keep [plugin 0.4.0](https://github.com/CandySunPlus/tern-nvim-file-opener/tree/7c80c138f027365516b21d69d5be366eb9829e4e).

Use **Tern 1.0.2 or later** to see the bundled Neovim icon in **Files → Open With** and the file block’s **⋯ → Open With** menu. Tern 1.0.1 loads the SVG in the plugin catalog but shows a puzzle piece in both menus. [Tern 1.0.2 fixed this](https://github.com/stencil-hq/tern/pull/188). If the SVG cannot load, Tern falls back to a puzzle piece.

Use the macOS desktop client for local or remote files, or the Windows desktop client for remote files only. The remote helper targets macOS and Linux (including WSL) Hosts with Neovim and standard Unix utilities. Windows uses the built-in Windows PowerShell to generate a unique ID for the remote Neovim socket; Neovim itself runs entirely on the remote Host. Windows local files retain Tern's built-in editor. Linux desktop, iOS, and web clients are not supported.

```sh
tern plugin install github.com/CandySunPlus/tern-nvim-file-opener
```

If replacing an earlier copy of the same plugin, append `--force`. To uninstall:

```sh
tern plugin remove nvim-file-opener
```

### Remote Host setup

1. Install the plugin in your desktop Tern (on Windows, run the command in a Windows pane, not in WSL). Then run **the same installation command in a terminal on each remote Host** you want to use (append `--force` to replace an old copy).
2. Make sure Neovim is installed **on that Host**. The Host must be a Tern remote session, not just an SSH shell opened within a local tab. The Files pane must be showing that remote Host's files. A Windows-local Files view of `\\wsl.localhost\...` is not a WSL remote Host.
3. Right-click a text file and choose **Open with Neovim**. The split and the Neovim process open on the remote Host; other files opened in the same Tern tab reuse it. No additional listener or exposed port is needed.

Neovim is discovered through PATH, common Unix/Homebrew locations, and the default Bob location. On a remote Host it is resolved by the editor's launch shell. The staging command and later reuse use the same Neovim binary. To override the binary, set `TERN_NVIM` to an absolute executable path in the relevant launch environment. The explicit Neovim action reports an error if a supported Neovim cannot be opened. Native Tern opens never require Neovim.

Reuse is per Tern tab, for editors opened by the current plugin instance. It does not adopt a manually launched Neovim, or one left open when the plugin is reloaded. Save your work before manually closing an editor. Communication uses a private local Unix socket, not a network listener.

## Icons

The **Open With** menu uses the [Boxicons Neovim mark](https://api.iconify.design/bxl/neovim.svg), adapted for Tern’s menu size and theme colors under the [MIT license](icons/Boxicons-LICENSE.txt). The plugin catalog keeps the original color icon.
