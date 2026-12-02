#!/bin/bash

set -euo pipefail

shopt -s failglob

export PROFILE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export APP_BIN="${PROFILE_DIR}/bin"

. "${APP_BIN}/sh/shell_fns" --source-only

generate_config_vars

echo "Machine: ${MACHINE} | Arch: ${ARCH}"
echo "Profile: ${PROFILE_DIR}"
echo ""

# --- Shell setup ---

# Ensure .zshrc exists
touch ~/.zshrc

# Source shell profiles
for profile_file in zsh_profile.sh myprofile.sh; do
    if grep -q "${PROFILE_DIR}/${profile_file}" ~/.zshrc 2>/dev/null; then
        echo "✓ ${profile_file} already sourced in ~/.zshrc"
    else
        echo "Adding ${profile_file} to ~/.zshrc"
        echo "source ${PROFILE_DIR}/${profile_file}" >> ~/.zshrc
    fi
done

# Ensure ~/.local/bin is in PATH via .zshrc
if grep -q '\.local/bin' ~/.zshrc 2>/dev/null; then
    echo "✓ ~/.local/bin already in PATH"
else
    echo 'export PATH="${HOME}/.local/bin:${PATH}"' >> ~/.zshrc
    echo "Added ~/.local/bin to PATH in ~/.zshrc"
fi

# mise shims in ~/.zshenv so shells that aren't interactive (agents, scripts, IDEs) get
# repo-pinned tools. Interactive shells also get them from bin/zsh/interactive.zsh.
touch ~/.zshenv
if grep -q 'mise}/shims' ~/.zshenv 2>/dev/null; then
    echo "✓ mise shims already in ~/.zshenv"
else
    cat >> ~/.zshenv <<'EOF'
# mise shims for every zsh, including non-interactive ones (agents, scripts, IDEs).
# Interactive shells also get these from ~/src/profile/bin/zsh/interactive.zsh.
_mise_shims="${MISE_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/mise}/shims"
[[ -d "$_mise_shims" && ":$PATH:" != *":$_mise_shims:"* ]] && export PATH="$_mise_shims:$PATH"
unset _mise_shims
EOF
    echo "Added mise shims to PATH in ~/.zshenv"
fi

# --- Prerequisites ---

# Install cargo (needed for bin/pc — the Rust pi-code session manager)
install_app "cargo"
. "$HOME/.cargo/env"

# Install just (task runner)
install_app "just"

# On Mac, install brew early
if [[ "${MACHINE}" == "Mac" ]]; then
    echo ""
    echo "Installing Homebrew..."
    install_app "brew"

    # Ensure brew is in PATH
    if [ -f /opt/homebrew/bin/brew ]; then
        export PATH="/opt/homebrew/bin:$PATH"
        eval "$(/opt/homebrew/bin/brew shellenv)"
    elif [ -f /usr/local/bin/brew ]; then
        export PATH="/usr/local/bin:$PATH"
        eval "$(/usr/local/bin/brew shellenv)"
    fi

    # Add brew to .zshrc if not present
    if ! grep -q "/opt/homebrew/bin" ~/.zshrc 2>/dev/null; then
        echo 'export PATH="/opt/homebrew/bin:$PATH"' >> ~/.zshrc
        echo "Added Homebrew to PATH in ~/.zshrc"
    fi
fi

# --- Runtime/version manager (mise) ---
# mise provides node + pnpm (CLI installers) and neovim. Bootstrap it before the
# core tools since `just nvim` now installs neovim via mise.
echo ""
echo "Installing mise (runtime/version manager)..."
install_app "mise"

# --- Neutralize vestigial ~/.npmrc prefix ---
# Pre-migration hosts carried `prefix=~/.local` in ~/.npmrc. Post mise+pnpm that
# is vestigial AND harmful: it made pnpm's global-bin-dir resolve to $SHIM_DIR
# (~/.local/bin), so hermes shims exec'd themselves (self-recursion). node/npm
# now come from mise; no hand-set prefix belongs here. Strip only the ~/.local
# prefix line (leave any other prefix untouched); back up first; drop the file
# if it empties. No-op when the vestige is absent.
if [[ -f ~/.npmrc ]] && grep -Eq '^[[:space:]]*prefix[[:space:]]*=[[:space:]]*(~|\$\{?HOME\}?)/\.local[[:space:]]*$' ~/.npmrc; then
    cp ~/.npmrc ~/.npmrc.bak
    grep -Ev '^[[:space:]]*prefix[[:space:]]*=[[:space:]]*(~|\$\{?HOME\}?)/\.local[[:space:]]*$' ~/.npmrc.bak > ~/.npmrc
    if [[ ! -s ~/.npmrc ]]; then rm -f ~/.npmrc; fi
    echo "✓ Removed vestigial 'prefix=~/.local' from ~/.npmrc (backup: ~/.npmrc.bak)"
fi

# --- Core tools ---

echo ""
echo "Installing core tools..."
just git
just tmux
just nvim
just fzf

# --- Platform-specific ---

if [[ "${MACHINE}" == "Mac" ]]; then
    echo ""
    echo "Running Mac-specific setup..."
    just mac
fi

# --- tmux plugin manager ---

if [[ ! -d ~/.tmux/plugins/tpm ]]; then
    echo "Installing tmux plugin manager..."
    git clone https://github.com/tmux-plugins/tpm ~/.tmux/plugins/tpm
else
    echo "✓ tmux plugin manager already installed"
fi

echo ""
echo "✓ Profile installation complete"
echo "  Run 'source ~/.zshrc' or start a new shell to activate"
echo "  Agentic toolkits (pi/hermes/atop/cosw): just agentic-dev"
echo "    host:    just agentic-dev --mode host"
echo "    sandbox: just agentic-dev --mode sandbox --project <name>"
