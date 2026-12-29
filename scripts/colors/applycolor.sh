#!/usr/bin/env bash

QUICKSHELL_CONFIG_NAME="end4-pC"
XDG_CONFIG_HOME="${XDG_CONFIG_HOME:-$HOME/.config}"
XDG_CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"
XDG_STATE_HOME="${XDG_STATE_HOME:-$HOME/.local/state}"
CONFIG_DIR="$XDG_CONFIG_HOME/quickshell/$QUICKSHELL_CONFIG_NAME"
CACHE_DIR="$XDG_CACHE_HOME/quickshell"
STATE_DIR="$XDG_STATE_HOME/quickshell"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

term_alpha=100
if [ ! -d "$STATE_DIR"/user/generated ]; then
  mkdir -p "$STATE_DIR"/user/generated
fi
cd "$CONFIG_DIR" || exit

declare -A colors
while IFS=':' read -r name val; do
  name=$(echo "$name" | xargs)
  val=$(echo "$val" | cut -d';' -f1 | xargs)
  if [[ "$name" == \$* && -n "$val" ]]; then
    colors["$name"]="${val#\#}"
  fi
done <"$STATE_DIR/user/generated/material_colors.scss"

replace_colors_in_file() {
  local target_file="$1"
  local name clean_name val
  for name in $(printf '%s\n' "${!colors[@]}" | awk '{ print length, $0 }' | sort -rn | cut -d' ' -f2-); do
    val="${colors[$name]}"
    clean_name="${name#\$}"
    sed -i "s|\\\$${clean_name} #|${val}|g" "$target_file"
  done
  sed -i -E "s|\\\$[a-zA-Z0-9_]+ #|888888|g" "$target_file"
}

apply_kitty() {
  if [ ! -f "$SCRIPT_DIR/terminal/kitty-theme.conf" ]; then
    echo "Template file not found for Kitty theme. Skipping that."
    return
  fi

  mkdir -p "$STATE_DIR"/user/generated/terminal
  local tmp_file="$STATE_DIR/user/generated/terminal/kitty-theme.conf.tmp"
  local final_file="$STATE_DIR/user/generated/terminal/kitty-theme.conf"

  cp "$SCRIPT_DIR/terminal/kitty-theme.conf" "$tmp_file"
  replace_colors_in_file "$tmp_file"
  mv -f "$tmp_file" "$final_file"

  local pid
  for pid in $(pgrep -x kitty); do
    kitten @ --to "unix:@kitty-$pid" set-colors --all --configured \
      "$final_file" >/dev/null 2>&1 ||
      kill -SIGUSR1 "$pid" 2>/dev/null
  done
}

apply_anyterm() {
  if [ ! -f "$SCRIPT_DIR/terminal/sequences.txt" ]; then
    echo "Template file not found for Terminal. Skipping that."
    return
  fi

  mkdir -p "$STATE_DIR"/user/generated/terminal
  local tmp_file="$STATE_DIR/user/generated/terminal/sequences.txt.tmp"
  local final_file="$STATE_DIR/user/generated/terminal/sequences.txt"

  cp "$SCRIPT_DIR/terminal/sequences.txt" "$tmp_file"
  replace_colors_in_file "$tmp_file"
  sed -i "s/\$alpha/$term_alpha/g" "$tmp_file"
  mv -f "$tmp_file" "$final_file"

  local tty comm
  while read -r tty comm; do
    if [[ "$tty" =~ ^pts/[0-9]+$ && "$comm" =~ ^(fish|bash|zsh)$ && -w "/dev/$tty" ]]; then
      cat "$final_file" >"/dev/$tty" 2>/dev/null &
    fi
  done < <(ps -u "$USER" -o tty=,comm=)
}

apply_term() {
  apply_kitty
  apply_anyterm
}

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
