#!/usr/bin/env bash

QUICKSHELL_CONFIG_NAME="ii"
XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
XDG_CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"
XDG_STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
CONFIG_DIR="$XDG_CONFIG_HOME/quickshell/$QUICKSHELL_CONFIG_NAME"
CACHE_DIR="$XDG_CACHE_HOME/quickshell"
STATE_DIR="$XDG_STATE_HOME/quickshell"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

term_alpha=100 #Set this to < 100 make all your terminals transparent
# sleep 0 # idk i wanted some delay or colors dont get applied properly
if [ ! -d "$STATE_DIR"/user/generated ]; then
  mkdir -p "$STATE_DIR"/user/generated
fi
cd "$CONFIG_DIR" || exit

colornames=''
colorstrings=''
colorlist=()
colorvalues=()

colornames=$(cat $STATE_DIR/user/generated/material_colors.scss | cut -d: -f1)
colorstrings=$(cat $STATE_DIR/user/generated/material_colors.scss | cut -d: -f2 | cut -d ' ' -f2 | cut -d ";" -f1)
IFS=$'\n'
colorlist=($colornames)     # Array of color names
colorvalues=($colorstrings) # Array of color values

apply_kitty() {  
  # Check if terminal escape sequence template exists
  if [ ! -f "$SCRIPT_DIR/terminal/kitty-theme.conf" ]; then
    echo "Template file not found for Kitty theme. Skipping that."
    return
  fi
  # Fill the template in a temp file and move it into place at once, so a kitty that
  # starts or reloads meanwhile never reads leftover "$term0 #" placeholders.
  mkdir -p "$STATE_DIR"/user/generated/terminal
  local tmp
  tmp="$(mktemp "$STATE_DIR"/user/generated/terminal/kitty-theme.conf.XXXXXX)"
  cp "$SCRIPT_DIR/terminal/kitty-theme.conf" "$tmp"
  for i in "${!colorlist[@]}"; do
    sed -i "s/${colorlist[$i]} #/${colorvalues[$i]#\#}/g" "$tmp"
  done
  mv "$tmp" "$STATE_DIR"/user/generated/terminal/kitty-theme.conf

  # Reload. SIGUSR1 makes kitty re-read its whole config, which also resets the
  # font size (zoom) of every window. Where remote control is reachable
  # (allow_remote_control + listen_on in the kitty theme template) only the colors are
  # updated; any instance without it falls back to SIGUSR1.
  local pid
  for pid in $(pgrep -x kitty); do
    kitten @ --to "unix:${XDG_RUNTIME_DIR:-/run/user/$UID}/kitty-$pid" set-colors --all --configured \
      "$STATE_DIR"/user/generated/terminal/kitty-theme.conf >/dev/null 2>&1 \
      || kill -SIGUSR1 "$pid" 2>/dev/null
  done
}

apply_anyterm() {
  # Check if terminal escape sequence template exists
  if [ ! -f "$SCRIPT_DIR/terminal/sequences.txt" ]; then
    echo "Template file not found for Terminal. Skipping that."
    return
  fi
  # Copy template
  mkdir -p "$STATE_DIR"/user/generated/terminal
  cp "$SCRIPT_DIR/terminal/sequences.txt" "$STATE_DIR"/user/generated/terminal/sequences.txt
  # Apply colors
  for i in "${!colorlist[@]}"; do
    sed -i "s/${colorlist[$i]} #/${colorvalues[$i]#\#}/g" "$STATE_DIR"/user/generated/terminal/sequences.txt
  done

  sed -i "s/\$alpha/$term_alpha/g" "$STATE_DIR/user/generated/terminal/sequences.txt"

  for file in /dev/pts/*; do
    if [[ $file =~ ^/dev/pts/[0-9]+$ ]]; then
      {
      cat "$STATE_DIR"/user/generated/terminal/sequences.txt >"$file"
      } & disown || true
    fi
  done
}

apply_btop() {
  [ -f "$SCRIPT_DIR/terminal/btop.theme" ] || return
  local dir="$XDG_CONFIG_HOME/btop/themes" tmp
  mkdir -p "$dir"
  tmp="$(mktemp "$dir/end4-pC.theme.XXXXXX")"
  cp "$SCRIPT_DIR/terminal/btop.theme" "$tmp"
  for i in "${!colorlist[@]}"; do
    sed -i "s/${colorlist[$i]} #/${colorvalues[$i]#\#}/g" "$tmp"
  done
  mv "$tmp" "$dir/end4-pC.theme"
  # Use it (transparent background) and reload running btops: SIGUSR2 re-reads config and theme
  local conf="$XDG_CONFIG_HOME/btop/btop.conf"
  if [ -f "$conf" ]; then
    sed -i -e 's/^color_theme = .*/color_theme = "end4-pC"/' -e 's/^theme_background = .*/theme_background = false/' "$conf"
  fi
  pkill -SIGUSR2 -x btop 2>/dev/null || true
}

apply_term() {
  apply_kitty
  apply_anyterm
  apply_btop
}

apply_qt() {
  sh "$CONFIG_DIR/scripts/kvantum/materialQT.sh"          # generate kvantum theme
  python "$CONFIG_DIR/scripts/kvantum/changeAdwColors.py" # apply config colors
}

# Check if terminal theming is enabled in config
CONFIG_FILE="$XDG_CONFIG_HOME/illogical-impulse/config.json"
if [ -f "$CONFIG_FILE" ]; then
  enable_terminal=$(jq -r '.appearance.wallpaperTheming.enableTerminal' "$CONFIG_FILE")
  if [ "$enable_terminal" = "true" ]; then
    apply_term &
  fi
else
  echo "Config file not found at $CONFIG_FILE. Applying terminal theming by default."
  apply_term &
fi

# apply_qt & # Qt theming is already handled by kde-material-colors
