#!/bin/sh
# Install Dea on macOS or Linux:
#
#   curl -fsSL https://dea.dardanica.app/install | sh
#
# It finds the latest release, downloads the build for this computer, checks it
# against the SHA-256 the release publishes, and installs it:
#   macOS            Dea.app into /Applications (or ~/Applications)
#   Arch Linux       the pacman package (asks for your password)
#   Debian / Ubuntu  the .deb package (asks for your password)
#   other Linux      an AppImage in ~/.local/bin, with a menu entry
#
# Options (environment variables):
#   DEA_VERSION=0.9.9    install that version instead of the latest
#   DEA_KIND=appimage    on Linux, force appimage, deb or pacman
#   DEA_DRY_RUN=1        say what would be done, and do nothing
#   NO_COLOR=1           plain text, no figure
set -eu

REPO="neonn0d/dea-releases"
have() { command -v "$1" >/dev/null 2>&1; }

# ---- what is printed ----
# Reveal the statue and the wordmark, then update one fixed panel in place.
# A pipe, log, NO_COLOR or a terminal too small for the panel gets plain text.
FANCY=0
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ] && [ "${TERM:-dumb}" != "dumb" ]; then
  dimensions=$(stty size 2>/dev/null </dev/tty) || dimensions=""
  height=${dimensions%% *}
  width=${dimensions#* }
  if [ "${width:-80}" -ge 64 ] && [ "${height:-24}" -ge 18 ]; then FANCY=1; fi
fi
B="" D="" FG="" M="" H="" G="" E="" R=""
if [ "$FANCY" = 1 ]; then
  B=$(printf '\033[1m'); R=$(printf '\033[0m')
  # Dea's cold-ink palette, with equivalents for older terminals.
  case "${COLORTERM:-}:${TERM:-}" in
    truecolor:*|24bit:*|*:*ghostty*|*:*direct*)
      FG=$(printf '\033[38;2;232;234;236m'); M=$(printf '\033[38;2;170;177;184m')
      D=$(printf '\033[38;2;139;146;152m'); H=$(printf '\033[38;2;58;64;70m')
      G=$(printf '\033[38;2;110;158;95m'); E=$(printf '\033[38;2;196;97;78m') ;;
    *:*256color*)
      FG=$(printf '\033[38;5;255m'); M=$(printf '\033[38;5;249m')
      D=$(printf '\033[38;5;246m'); H=$(printf '\033[38;5;238m')
      G=$(printf '\033[38;5;107m'); E=$(printf '\033[38;5;167m') ;;
    *)
      FG=""; M=$(printf '\033[2m'); D=$M; H=$M
      G=$(printf '\033[32m'); E=$(printf '\033[31m') ;;
  esac
fi
TOTAL=16 # fourteen rows of art, a gap, and a status strip
COL=23   # where the text starts
STEP=0
UI_IDLE=0
UI_FAILED=0
short_version=""

# Write a row (the cursor always returns to the line below the panel).
put_at() {
  up=$((TOTAL - $1 + 1))
  printf '\033[%dA\033[%dG\033[K%s%s\033[%dB\r' "$up" "$2" "$3" "$R" "$up"
}
put() { put_at "$1" "$COL" "$2"; }

# The original 14-row statue, padded to sixteen cells.
# The lettering beside it is rasterized from brand/dea-wordmark-320.svg.
logo_row() {
  case "$1" in
    1) ART='      ⣰⣶⡀       '; MARK='⠘⣿⠉⠉⠛⠳⣦⣀' ;;
    2) ART='      ⢻⣿⣧       '; MARK=' ⣿    ⠈⢻⣦' ;;
    3) ART='      ⣠⣿⣿⣤      '; MARK=' ⣿      ⣿⡆ ⢀⡴⠚⠛⠓⢦⡀  ⡴⠚⠛⠳⣦' ;;
    4) ART='     ⢸⣿⡿⣿⣿⡇     '; MARK=' ⣿      ⣿⠇ ⣾⣁⣀⣀⣀⣈⣷   ⢀⣀⡤⣿⡇' ;;
    5) ART='     ⣿⢙⡽⣿⣿⡇     '; MARK=' ⣿     ⣴⠏  ⣿⡅⠉⠉⠉⠁  ⢠⡾⠋  ⢸⡇' ;;
    6) ART='    ⣼⠏⣿⣿⣿⣿⣿     '; MARK='⢠⣿⣤⣤⡤⠶⠛⠁   ⠈⠻⢦⣄⣠⡤⠞ ⠘⢷⣤⣠⠴⢿⣇' ;;
    7) ART='   ⡼⠋⢸⣿⣿⣿⡟⡻     '; MARK='' ;;
    8) ART=' ⢀⣰⠇ ⢸⣿⡿⣿⡇⡟     '; MARK='' ;;
    9) ART=' ⣩⢣  ⢸⣿⣇⣿⡇⠁     '; MARK='' ;;
    10) ART='⠈⡙⡎  ⢸⣿⣸⣿⣿      '; MARK='' ;;
    11) ART='⠐⠃   ⢸⡏⣿⣿⣿      '; MARK='' ;;
    12) ART='     ⠈⢹⡇⣿⣿⡄     '; MARK='' ;;
    13) ART='     ⢀⣿⢇⣿⡿⣧     '; MARK='' ;;
    14) ART='    ⠠⠾⠿⠾⠿⠿⠙⠂    '; MARK='' ;;
  esac
  LOGO_LINE="  $2$ART    $MARK$R"
}

stages() {
  strip=""
  for step in 1 2 3 4; do
    case "$step" in 1) label=Release ;; 2) label=Download ;; 3) label=Verify ;; 4) label=Install ;; esac
    if [ "$UI_FAILED" = 1 ] && [ "$step" -eq "$STEP" ]; then dot="${E}×"; color=$E
    elif [ "$step" -lt "$STEP" ]; then dot="${G}✓"; color=$M
    elif [ "$step" -eq "$STEP" ] && [ "$UI_IDLE" = 0 ]; then dot="${FG}◉"; color=$FG
    else dot="${H}·"; color=$D; fi
    strip="$strip$dot$R $color$label$R  "
  done
  put_at 16 3 "$strip"
}

counter() {
  shown=$STEP
  [ "$shown" -gt 4 ] && shown=4
  [ "$UI_IDLE" = 1 ] && shown=$((shown - 1))
  put 14 "${D}0$shown / 04${short_version:+ · $short_version}"
}

meter() {
  bar=$(printf '%*s' "$1" '' | sed 's/ /━/g')
  rest=$(printf '%*s' "$((24 - $1))" '' | sed 's/ /─/g')
  put 13 "$FG$bar$R$H$rest$R  $D$2%"
}

banner() {
  [ "$FANCY" = 1 ] || { printf 'Dea installer\n'; return 0; }
  printf '\n'
  for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14; do
    logo_row "$i" "$H"
    printf '%s\n' "$LOGO_LINE"
  done
  printf '\n\n'
  # A single downward reveal, without clearing the screen or hiding the cursor.
  for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14; do
    logo_row "$i" "$FG"
    put_at "$i" 1 "$LOGO_LINE"
    case "$i" in 2|4|6|8|10|12) sleep 0.14 ;; esac
  done
  put 8 "${H}────────────────────────────────"
  meter 0 0
  stages
}

platform_info() {
  if [ "$FANCY" = 1 ]; then
    case "$kind" in
      mac) platform=$where ;;
      pacman) platform="Linux / $machine / pacman" ;;
      deb) platform="Linux / $machine / .deb" ;;
      appimage) platform="Linux / $machine / AppImage" ;;
    esac
    put 7 "$D$platform"
  fi
}

# The terminal advances the status strip at each stage. Logs retain each
# finished step and the existing in-progress messages.
ok() {
  if [ "$FANCY" = 0 ]; then printf '%s%s\n' "$1" "${2:+: $2}"; fi
}
doing() {
  STEP=$1
  if [ "$FANCY" = 1 ]; then
    title_color=$FG
    [ "$STEP" -eq 5 ] && title_color=$G
    put 10 "$title_color$B$2"
    put 11 "$M$3"
    counter
    stages
  elif [ -n "${4:-}" ]; then printf '%s\n' "$4"; fi
}
fail() {
  # A log is printed *after* updating the panel, so it cannot displace it.
  # "-" means another command may already have printed below the panel.
  if [ "$FANCY" = 1 ] && [ "${2:-}" != "-" ]; then
    UI_FAILED=1
    put 10 "${E}${B}Installation stopped"
    put 11 "${M}Not installed"
    stages
  fi
  if [ -n "${2:-}" ] && [ "$2" != "-" ]; then cat "$2" >&2; fi
  if [ "$FANCY" = 1 ]; then printf '\n  %s%s%s\n' "$E" "$1" "$R" >&2
  else printf 'Dea install: %s\n' "$1" >&2; fi
  exit 1
}

have curl || { printf 'Dea install: curl is needed.\n' >&2; exit 1; }
os=$(uname -s)
machine=$(uname -m)
# A package install needs root. Ask for the password now, before the figure is
# drawn, so the question does not land in the middle of it.
if [ "$os" = "Linux" ] && [ -z "${DEA_DRY_RUN:-}" ] && [ "$(id -u)" != "0" ] && have sudo && { [ "${DEA_KIND:-}" = "pacman" ] || [ "${DEA_KIND:-}" = "deb" ] || { [ -z "${DEA_KIND:-}" ] && { have pacman || have apt-get; }; }; }; then
  sudo -n true 2>/dev/null || { printf 'Installing Dea as a system package needs your password.\n'; sudo -v || { printf 'Dea install: no password given, nothing installed.\n' >&2; exit 1; }; }
fi
banner

# ---- which release file suits this computer ----
case "$os" in
  Darwin)
    # A terminal running under Rosetta reports x86_64 on an Apple silicon Mac.
    if [ "$machine" = "arm64" ] || [ "$(sysctl -n sysctl.proc_translated 2>/dev/null || echo 0)" = "1" ]; then suffix="-arm64.zip"; where="macOS, Apple silicon"; else suffix="-x64.zip"; where="macOS, Intel"; fi
    kind="mac"
    ;;
  Linux)
    [ "$machine" = "x86_64" ] || fail "Dea for Linux is built for x86_64 only; this computer is $machine."
    kind="${DEA_KIND:-}"
    if [ -z "$kind" ]; then
      if have pacman; then kind="pacman"; elif have apt-get; then kind="deb"; else kind="appimage"; fi
    fi
    case "$kind" in
      pacman) suffix="-x86_64.pkg.tar.xz"; where="Linux, pacman package" ;;
      deb) suffix="-amd64.deb"; where="Linux, .deb package" ;;
      appimage) suffix="-x86_64.AppImage"; where="Linux, AppImage" ;;
      *) fail "DEA_KIND must be appimage, deb or pacman." ;;
    esac
    ;;
  *) fail "This script installs Dea on macOS and Linux. For Windows, download the installer from https://github.com/$REPO/releases" ;;
esac
ok "$where"
platform_info

# ---- the release, from GitHub: file names, sizes, checksums, addresses ----
if [ -n "${DEA_VERSION:-}" ]; then api="https://api.github.com/repos/$REPO/releases/tags/v${DEA_VERSION#v}"; else api="https://api.github.com/repos/$REPO/releases/latest"; fi
if [ -n "${DEA_VERSION:-}" ]; then
  doing 1 "Finding release" "Looking up requested release" "Looking for the release ..."
else
  doing 1 "Finding release" "Looking up latest release" "Looking for the release ..."
fi
release=$(curl -fsSL --retry 3 --retry-delay 1 --connect-timeout 20 -H "Accept: application/vnd.github+json" "$api" 2>/dev/null) || fail "Could not read the release from GitHub. Check your connection, or download from https://github.com/$REPO/releases"

# One line per file: name, size, checksum, address.
files=$(printf '%s\n' "$release" | awk '
  /"name": *"Dea-/ { name = $0; sub(/.*"name": *"/, "", name); sub(/".*/, "", name) }
  /"size": *[0-9]/ { size = $0; sub(/.*"size": */, "", size); sub(/[^0-9].*/, "", size) }
  /"digest": *"sha256:/ { digest = $0; sub(/.*"sha256:/, "", digest); sub(/".*/, "", digest) }
  /"browser_download_url":/ { url = $0; sub(/.*"browser_download_url": *"/, "", url); sub(/".*/, "", url); if (name != "") print name, size + 0, (digest == "" ? "-" : digest), url; name = ""; digest = ""; size = "" }
')
# The name must be exactly Dea-<version><suffix>: "-x64.zip" alone would also
# match the Windows zip.
line=$(printf '%s\n' "$files" | awk -v s="$suffix" '{ v = $1; if (substr(v, 1, 4) != "Dea-" || length(v) <= length(s) + 4) next; if (substr(v, length(v) - length(s) + 1) != s) next; mid = substr(v, 5, length(v) - length(s) - 4); if (mid ~ /^[0-9][0-9.]*$/) { print; exit } }')
[ -n "$line" ] || fail "This release has no ${suffix#-} build. See https://github.com/$REPO/releases"
name=$(printf '%s' "$line" | awk '{print $1}')
size=$(printf '%s' "$line" | awk '{print $2}')
sum=$(printf '%s' "$line" | awk '{print $3}')
url=$(printf '%s' "$line" | awk '{print $4}')
version=${name#Dea-}; version=${version%"$suffix"}
printf '%s' "$sum" | grep -Eq '^[0-9a-f]{64}$' || fail "The release publishes no checksum for $name, so it will not be installed."
case "$url" in https://github.com/"$REPO"/releases/download/*) ;; *) fail "Unexpected download address: $url" ;; esac
mb=$(( (size + 524288) / 1048576 ))
short_version=$(printf '%.20s' "$version")
if [ -n "${DEA_VERSION:-}" ]; then ok "Dea $version"; else ok "Dea $version" "latest release"; fi

if [ -n "${DEA_DRY_RUN:-}" ]; then
  ok "Dry run" "would download $name, $mb MB"
  if [ "$FANCY" = 1 ]; then
    UI_IDLE=1
    doing 2 "Dry run — no changes" "Would download $mb MB"
    printf '\n  %s\n' "$name"
  fi
  exit 0
fi

tmp=$(mktemp -d "${TMPDIR:-/tmp}/dea-install.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
trap 'exit 130' INT TERM

# ---- download, with a bar that follows the file as it grows ----
doing 2 "Downloading" "0 / $mb MB"
if [ "$FANCY" = 1 ]; then
  curl -fsL --retry 3 --retry-delay 1 --connect-timeout 20 -o "$tmp/$name" "$url" &
  pid=$!
  while kill -0 "$pid" 2>/dev/null; do
    got_bytes=0; [ -f "$tmp/$name" ] && got_bytes=$(wc -c < "$tmp/$name")
    got_bytes=$((got_bytes + 0))
    n=0; pct=0
    if [ "$size" -gt 0 ]; then n=$((got_bytes * 24 / size)); pct=$((got_bytes * 100 / size)); fi
    [ "$n" -gt 24 ] && n=24
    [ "$pct" -gt 100 ] && pct=100
    put 11 "$M$((got_bytes / 1048576)) / $mb MB"
    meter "$n" "$pct"
    sleep 0.2
  done
  wait "$pid" || fail "The download failed. Try again."
else
  printf 'Downloading %s (%s MB) ...\n' "$name" "$mb"
  curl -fsL --retry 3 --retry-delay 1 --connect-timeout 20 -o "$tmp/$name" "$url" || fail "The download failed. Try again."
fi
ok "Downloaded" "$mb MB"
if [ "$FANCY" = 1 ]; then meter 24 100; fi

doing 3 "Verifying archive" "Checking SHA-256"
if have sha256sum; then got=$(sha256sum "$tmp/$name" | awk '{print $1}'); elif have shasum; then got=$(shasum -a 256 "$tmp/$name" | awk '{print $1}'); else fail "Neither sha256sum nor shasum is available to check the download."; fi
[ "$got" = "$sum" ] || fail "The download does not match the release's checksum, so it was not installed. Try again."
ok "Checksum matches"

# sudo for a package install; plain when already root. The password question
# appears under the figure.
as_root() {
  if [ "$(id -u)" = "0" ]; then "$@"; return; fi
  have sudo || fail "This step needs root. Run it yourself: $*"
  # A password question prints lines of its own; under the figure they would
  # push the steps out of place, so the rest is printed as plain lines.
  if [ "$FANCY" = 1 ] && ! sudo -n true 2>/dev/null; then FANCY=0; B=""; D=""; G=""; E=""; R=""; printf '\n'; fi
  sudo "$@"
}

case "$kind" in
  mac)
    doing 4 "Installing" "Dea.app"
    if pgrep -x Dea >/dev/null 2>&1; then fail "Dea is running. Quit it, then run this again."; fi
    # ditto keeps the app bundle intact (links, permissions); unzip can break it.
    ditto -x -k "$tmp/$name" "$tmp/app" || fail "Could not unpack $name." -
    app=$(find "$tmp/app" -maxdepth 1 -name '*.app' -type d | head -n 1)
    [ -n "$app" ] || fail "No app found inside $name."
    dest="/Applications"
    if [ ! -w "$dest" ]; then dest="$HOME/Applications"; mkdir -p "$dest"; fi
    target="$dest/$(basename "$app")"
    rm -rf "$target"
    mv "$app" "$target"
    # A file fetched by curl is not marked as downloaded from the internet, so
    # macOS opens it without the unsigned-app block. Clear the mark anyway, in
    # case this file passed through something that set it.
    xattr -dr com.apple.quarantine "$target" 2>/dev/null || true
    ok "Installed" "$target"
    ;;
  pacman)
    doing 4 "Installing" "pacman package" "Installing the package ..."
    as_root pacman -U --noconfirm "$tmp/$name" >"$tmp/log" 2>&1 || fail "pacman could not install the package." "$tmp/log"
    ok "Installed" "pacman package"
    ;;
  deb)
    doing 4 "Installing" ".deb package" "Installing the package ..."
    chmod 755 "$tmp"; chmod 644 "$tmp/$name"
    as_root apt-get install -y "$tmp/$name" >"$tmp/log" 2>&1 || fail "apt could not install the package." "$tmp/log"
    ok "Installed" ".deb package"
    ;;
  appimage)
    doing 4 "Installing" "AppImage"
    bin="${DEA_BIN_DIR:-$HOME/.local/bin}"
    data="${XDG_DATA_HOME:-$HOME/.local/share}"
    mkdir -p "$bin" "$data/applications" "$data/icons/hicolor/256x256/apps"
    mv "$tmp/$name" "$bin/dea"
    chmod +x "$bin/dea"
    curl -fsSL --retry 2 -o "$data/icons/hicolor/256x256/apps/dea.png" "https://raw.githubusercontent.com/$REPO/main/dea.png" 2>/dev/null || true
    cat > "$data/applications/dea.desktop" <<EOF
[Desktop Entry]
Name=Dea
Comment=A browser your coding agent can use
Exec=$bin/dea %U
Icon=dea
Type=Application
Categories=Development;
StartupWMClass=dea
Terminal=false
EOF
    ok "Installed" "$bin/dea"
    ;;
esac

# Only reached after installation succeeds (never in a dry run).
case "$kind" in
  mac) open_hint="Open Dea from Applications." ;;
  *) open_hint="Open from your app launcher." ;;
esac
doing 5 "Dea $short_version ready" "$open_hint" "Dea $version ready. $open_hint"
if [ "$FANCY" = 1 ]; then
  # Preserve the installed path without risking a wrapped cursor-update row.
  case "$kind" in
    mac) printf '\n  %sInstalled at: %s%s\n' "$M" "$target" "$R" ;;
    appimage) printf '\n  %sInstalled at: %s/dea%s\n' "$M" "$bin" "$R" ;;
  esac
  if [ "$version" != "$short_version" ]; then printf '  Dea %s\n' "$version"; fi
fi
