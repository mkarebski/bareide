# BareIDE

## Table of contents

- [Introduction](#introduction)
  - [Keep your Neovim configuration](#keep-your-neovim-configuration)
  - [Keyboard shortcuts](#keyboard-shortcuts)
- [Prerequisites](#prerequisites)
  - [Install the tools on Pop!_OS or Ubuntu](#install-the-tools-on-pop_os-or-ubuntu)
  - [Other Linux distributions](#other-linux-distributions)
  - [Add local bin to your PATH](#add-local-bin-to-your-path)
  - [Neovim configuration](#neovim-configuration)
- [Install from GitHub](#install-from-github)
- [Install on Windows with WSL 2](#install-on-windows-with-wsl-2)
- [Usage](#usage)
  - [Open a project](#open-a-project)
  - [Compare files side by side](#compare-files-side-by-side)
  - [Use BareIDE as an external editor](#use-bareide-as-an-external-editor)
- [Known issues and limitations](#known-issues-and-limitations)
- [In progress](#in-progress)
  - [Regression checks](#regression-checks)

## Introduction

When I work with coding agents, I spend most of my time browsing the project, reviewing changes, and making edits of my own. My personal hardware I use is Huawei MateBook 13 with 8 GB of RAM and an Intel Core i5-8265U, a processor released in 2018. On that laptop, IntelliJ IDEA, GoLand, and Rider felt too heavy for this workflow. I wanted a lighter setup with the features I use every day.

Starting with Neovim meant arranging the editor, file tree, and terminals myself. Coming from IntelliJ IDEA, I also had to learn a new set of commands and habits just to get back to editing comfortably.

BareIDE is where I landed. It gives me the terminal-first setup I wanted with the layout and shortcuts I already know from IntelliJ IDEA.

BareIDE opens each project in its own WezTerm window, with a file tree on the left, tabs over the editor, and a terminal across the bottom quarter. It loads your existing Neovim configuration.

> We're building an IDE, not a hobby around configuring an IDE.

I prefer native features and add a plugin when it solves a real problem. The setup is done when I can focus on the code and get on with the work.

### Keep your Neovim configuration

BareIDE is meant to sit on top of your existing Neovim setup. The launcher loads your usual `init.lua` and applies BareIDE's layout and shortcuts for that session. Your configuration files stay in place.

- **If you already use Neovim**, keep your `init.lua` and add any missing plugins through your current plugin manager. Replacing the file with the example would discard your settings.
- **For a fresh Neovim setup**, the [example configuration](#neovim-configuration) prompts you to download Neo-tree, Telescope, Catppuccin, and their listed dependencies using `vim.pack`. Neovim stores the plugins in its data directory and writes a lockfile alongside the configuration.
- **My personal setup** uses lazy.nvim to install its plugins, including nvim-treesitter, and downloads the Lua, YAML, and JSON parsers. Those extra downloads come from my own Neovim configuration.

### Keyboard shortcuts

| Shortcut | Action | Origin | Handled by |
| --- | --- | --- | --- |
| `Alt+1` | Toggle the project explorer in normal mode | IntelliJ IDEA | Neovim (Neo-tree) |
| `Alt+F12` | Show or hide the bottom terminal panes | IntelliJ IDEA | WezTerm |
| `Ctrl+Shift+5` (`%`) | Open a terminal beside the selected pane | WezTerm split shortcut adapted by BareIDE | WezTerm |
| `Ctrl+Shift+'` (`"`) | Open a terminal below the selected pane | WezTerm split shortcut adapted by BareIDE | WezTerm |
| `Ctrl+W`, then `↑`, `↓`, `←`, or `→` | Move focus between editor windows and terminal panes | Neovim shortcut extended by BareIDE | Neovim and WezTerm |
| `Ctrl+W`, then `c` | Close the current editor window | Neovim default | Neovim |
| `Ctrl+W`, then `o` | Keep only the current Neovim window. Press `Alt+1` to restore the project explorer | Neovim default | Neovim |
| `Ctrl+S` | Save the current file in normal mode | Standard save shortcut | Neovim |
| `Ctrl+E` | Open recent project files in normal or insert mode | IntelliJ IDEA | Neovim (Telescope) |
| `Ctrl+Alt+Shift+Insert` | Open a blank draft tab ready for pasting | Inspired by IntelliJ IDEA scratch buffers | Neovim |
| Tap `Ctrl`, then hold `Ctrl` and press `↑` or `↓` | Add a cursor on the line above or below | IntelliJ IDEA | WezTerm recognizes the shortcut and Neovim adds the cursor |
| `Ctrl+Shift+↑` / `Ctrl+Shift+↓` | Add a cursor on the line above or below | BareIDE | Neovim |
| `Ctrl+L` | Clear extra cursors in normal mode | Neovim 0.13 default | Neovim |
| `<Leader> f f` | Find project files | Example Neovim configuration | Neovim (Telescope) |
| `<Leader> f a` | Find files including hidden files (Find All) | Example Neovim configuration | Neovim (Telescope) |
| `<Leader> f g` | Search file contents with Live Grep | Example Neovim configuration | Neovim (Telescope and ripgrep) |
| `<Leader> f b` | Find open buffers | Example Neovim configuration | Neovim (Telescope) |
| `<Leader> f h` | Search Neovim help tags | Example Neovim configuration | Neovim (Telescope) |

The `<Leader>` rows come from the example `init.lua` under [Neovim configuration](#neovim-configuration). It sets `<Leader>` to Space. For example, press Space, then `f`, then `a` for Find All.

Reference keymaps are available in the [IntelliJ IDEA documentation](https://www.jetbrains.com/help/idea/reference-keymap-win-default.html) and the [WezTerm documentation](https://wezterm.org/config/default-keys.html).

- In the recent files picker, type part of a filename and press Enter to open the selected file.
- A draft lives in the current Neovim session. Use `:write path/to/file` to keep it after closing BareIDE.
- Multiple cursors use [Neovim 0.13 or newer](https://neovim.io/news/release-0.13/). The double-`Ctrl` sequence has been tested in the WezTerm GUI.
- Use `Ctrl+W` with an arrow in Neovim normal mode. Focus moves to the adjacent editor window or, at the edge, to a WezTerm pane. In a terminal pane, press `Ctrl+W` twice to send a literal `Ctrl+W` to the shell.

## Prerequisites

| Tool | Version or purpose |
| --- | --- |
| WezTerm | Use release `20240203-110809-5046fc22` or newer. This is the release used for regression checks. |
| Neovim | 0.13 or newer |
| Git, `sh`, and `coreutils` | Clone BareIDE and run the launcher, which uses `realpath` and `dirname`. |
| ripgrep (optional) | Used by Telescope's Live Grep. |

### Install the tools on Pop!_OS or Ubuntu

Run these commands in Linux or in Ubuntu under WSL. They install Git and the download tools, then configure the [official WezTerm APT repository](https://wezterm.org/install/linux.html#using-the-apt-repo).

```sh
sudo apt update
sudo apt install git curl gnupg tar coreutils
curl -fsSL https://apt.fury.io/wez/gpg.key |
  sudo gpg --dearmor -o /usr/share/keyrings/wezterm-fury.gpg
sudo chmod 644 /usr/share/keyrings/wezterm-fury.gpg
sudo tee /etc/apt/sources.list.d/wezterm.sources >/dev/null <<'EOF'
Types: deb
URIs: https://apt.fury.io/wez/
Suites: *
Components: *
Signed-By: /usr/share/keyrings/wezterm-fury.gpg
EOF
sudo apt update
sudo apt install wezterm
```

If you already installed WezTerm, keep that installation and check it with `wezterm --version`.

Install the official Linux x86-64 build of Neovim if you need to install or upgrade it. For another architecture, see the [Neovim installation guide](https://neovim.io/doc/install/).

```sh
mkdir -p "$HOME/.local/opt" "$HOME/.local/bin"
nvim_archive=$(mktemp)
curl -fL https://github.com/neovim/neovim/releases/latest/download/nvim-linux-x86_64.tar.gz -o "$nvim_archive" &&
  tar -xzf "$nvim_archive" -C "$HOME/.local/opt" &&
  ln -s "$HOME/.local/opt/nvim-linux-x86_64/bin/nvim" "$HOME/.local/bin/nvim"
```

After adding your local bin directory to `PATH`, run `nvim --version` to confirm which installation your shell finds.

### Other Linux distributions

Install the prerequisites using your distribution's package manager or the official [WezTerm](https://wezterm.org/install/linux.html) and [Neovim](https://neovim.io/doc/install/) installation guides. Copy your existing Neovim configuration to `~/.config/nvim/` or use the [example below](#neovim-configuration).

Then follow the same [GitHub installation steps](#install-from-github). Keep `wezterm.lua` in the BareIDE checkout. The launcher loads it directly.

### Add local bin to your PATH

BareIDE's [installation step](#install-from-github) creates a symlink in `~/.local/bin`. If that directory is missing from your `PATH`, add it using the command for your shell. In WSL, run the Bash command inside Ubuntu.

**Bash**

```bash
printf '%s\n' 'export PATH="$HOME/.local/bin:$PATH"' >> "$HOME/.bashrc"
source "$HOME/.bashrc"
```

**Zsh**

```zsh
printf '%s\n' 'export PATH="$HOME/.local/bin:$PATH"' >> "$HOME/.zshrc"
source "$HOME/.zshrc"
```

After creating the symlink, run `command -v bareide`. It should print the path to `~/.local/bin/bareide`.

### Neovim configuration

BareIDE uses Neo-tree for the project explorer, Telescope for recent files, and Catppuccin for themes. If you already have a Neovim configuration, keep it and add any missing plugins through your current plugin manager.

If you are starting with a fresh Neovim configuration, create the directory with `mkdir -p "$HOME/.config/nvim"` and save the following as `~/.config/nvim/init.lua`. Run `nvim` once and follow the plugin installation prompt.

```lua
vim.g.mapleader = " "

vim.pack.add({
  "https://github.com/nvim-lua/plenary.nvim",
  "https://github.com/MunifTanjim/nui.nvim",
  { src = "https://github.com/nvim-neo-tree/neo-tree.nvim", version = vim.version.range("3") },
  "https://github.com/nvim-telescope/telescope.nvim",
  { src = "https://github.com/catppuccin/nvim", name = "catppuccin" },
})

local telescope = require("telescope.builtin")
vim.keymap.set("n", "<Leader>ff", telescope.find_files, { desc = "Find files" })
vim.keymap.set("n", "<Leader>fa", function()
  telescope.find_files({ hidden = true })
end, { desc = "Find files including hidden files" })
vim.keymap.set("n", "<Leader>fg", telescope.live_grep, { desc = "Search file contents" })
vim.keymap.set("n", "<Leader>fb", telescope.buffers, { desc = "Find open buffers" })
vim.keymap.set("n", "<Leader>fh", telescope.help_tags, { desc = "Search help" })
```

For `<Leader> f g`, install ripgrep with `sudo apt install ripgrep`. If your existing configuration installs parsers through [nvim-treesitter](https://github.com/nvim-treesitter/nvim-treesitter#requirements), it also needs `curl`, `tar`, a C compiler, and Tree-sitter CLI 0.26.1 or newer. The example configuration above does not use nvim-treesitter.

## Install from GitHub

Clone the BareIDE repository and link the launcher into your local bin directory.

```sh
mkdir -p "$HOME/src" "$HOME/.local/bin"
git clone https://github.com/mkarebski/bareide.git "$HOME/src/bareide"
ln -s "$HOME/src/bareide/bareide" "$HOME/.local/bin/bareide"
command -v bareide
bareide "$HOME/src/bareide"
```

## Install on Windows with WSL 2

Run the Linux version of BareIDE inside Ubuntu on WSL 2. WSLg displays its WezTerm window on the Windows desktop. Install WezTerm and Neovim **inside Ubuntu** so the launcher and terminal panes use the same Linux environment.

1. If WSL is missing, run `wsl --install -d Ubuntu` in an administrator Windows terminal and restart if prompted. If Ubuntu is already installed, run `wsl --update` and check its version with `wsl -l -v`. If Ubuntu shows version 1, convert it with `wsl --set-version Ubuntu 2`. [Microsoft's WSL installation guide](https://learn.microsoft.com/windows/wsl/install) · [WSLg requirements](https://learn.microsoft.com/windows/wsl/tutorials/gui-apps)
2. Open Ubuntu and follow the [prerequisites](#prerequisites) and [GitHub installation](#install-from-github) steps inside Ubuntu.
3. From Ubuntu, open your project with `bareide /path/to/project`. If no window appears, try `wezterm start` from the same Ubuntu shell to check whether WSLg can open WezTerm on its own.

## Usage

### Open a project

Run `bareide .` in a project directory or pass its path directly, as in `bareide /path/to/project`. The default theme is Catppuccin Latte. Use `bareide --theme dark .` for Catppuccin Mocha.

Run `bareide --version` to print the version. The command and the title of each new window use the version in [`VERSION`](VERSION).

### Compare files side by side

Right-click the second file's tab and choose **Split Vertically** to open it to the right of the current file. Run `:diffthis` in both editor windows to highlight differences. Use `:diffoff!` to end the comparison.

The tab menu also contains **Close** and **Close Others**. Both keep files with unsaved changes open.

### Use BareIDE as an external editor

Open the same project in BareIDE and in the application you use to run it. Edit and save source files in BareIDE. For example, open a Godot project in both apps, write GDScript in BareIDE, and run the game from Godot.

With [Godot for Linux](https://godotengine.org/download/linux/) installed and `godot` on your `PATH`, run these commands from the directory containing `project.godot`.

```sh
godot --editor --path . &
bareide .
```

On WSL, run both apps in the same Ubuntu distribution and keep the project under your Linux home directory. [Microsoft's guidance on WSL file storage](https://learn.microsoft.com/windows/wsl/setup/environment#file-storage)

For GDScript completion and diagnostics, keep the Godot editor open. Add this to your Neovim configuration to connect to [Godot's built-in language server](https://docs.godotengine.org/en/stable/tutorials/editor/external_editor.html).

```lua
vim.lsp.config("gdscript", {
  cmd = vim.lsp.rpc.connect("127.0.0.1", 6005),
  filetypes = { "gdscript" },
  root_markers = { "project.godot" },
})
vim.lsp.enable("gdscript")
```

## Known issues and limitations

- The launcher is a Linux shell script. The Windows instructions use WSL 2 and WSLg. The complete setup has been tested on Linux, and the WSL instructions have yet to be verified on a Windows machine.
- Long paths or many open files can cause file tabs to be clipped in narrow editor splits.

## In progress

### Regression checks

Run `./tests/run.sh` after changing BareIDE. It uses the installed Neovim plugins, WezTerm, and ripgrep on Linux or WSL. The checks cover launcher arguments, themes, terminal layout and key bindings, the project explorer, Telescope results and previews, editor splits, drafts, and multicursor editing.

The suite runs without a graphical session. Check mouse interactions and key delivery in a real WezTerm window when changing those bindings.
