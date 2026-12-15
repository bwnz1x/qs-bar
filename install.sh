#!/usr/bin/env bash
set -e

# Colors for terminal output
RED='\033[0;31m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

echo -e "${BLUE}====================================================${NC}"
echo -e "${BLUE}   qs-bar (YoRHa OS / Dynamic Island) - Installer   ${NC}"
echo -e "${BLUE}====================================================${NC}"

# Parse Command Line Options
LEGION_OPT=""
SCALE_OPT=""
THEME_OPT=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        --enable-legion|--with-legion)
            LEGION_OPT="enable"
            shift
            ;;
        --disable-legion|--no-legion|--without-legion)
            LEGION_OPT="disable"
            shift
            ;;
        --scale)
            SCALE_OPT="$2"
            shift 2
            ;;
        --scale=*)
            SCALE_OPT="${1#*=}"
            shift
            ;;
        --theme)
            THEME_OPT="$2"
            shift 2
            ;;
        --theme=*)
            THEME_OPT="${1#*=}"
            shift
            ;;
        --yorha)
            THEME_OPT="yorha"
            shift
            ;;
        --island)
            THEME_OPT="island"
            shift
            ;;
        *)
            shift
            ;;
    esac
done

# Detect Package Manager
if command -v pacman &>/dev/null; then
    PKG_MANAGER="pacman"
else
    echo -e "${YELLOW}Warning: Non-Arch Linux system detected. Please ensure dependencies are manually installed.${NC}"
    PKG_MANAGER="unknown"
fi

# 1. Dependency List
PACKAGES=(
    "quickshell"
    "networkmanager"
    "bluez"
    "bluez-utils"
    "power-profiles-daemon"
    "brightnessctl"
    "playerctl"
    "wireplumber"
    "pipewire"
    "wlogout"
    "libnotify"
)

FONTS=(
    "inter-font"
    "ttf-meslo-nerd"
)

if [ "$PKG_MANAGER" = "pacman" ]; then
    echo -e "\n${BLUE}[1/4] Checking system dependencies...${NC}"
    MISSING_PKGS=()

    # Check for either Hyprland or Niri
    if ! pacman -Qi "hyprland" &>/dev/null && ! pacman -Qi "niri" &>/dev/null && ! pacman -Qg "hyprland" &>/dev/null && ! pacman -Qg "niri" &>/dev/null; then
        MISSING_PKGS+=("hyprland")
    fi

    for pkg in "${PACKAGES[@]}"; do
        if ! pacman -Qi "$pkg" &>/dev/null && ! pacman -Qg "$pkg" &>/dev/null; then
            MISSING_PKGS+=("$pkg")
        fi
    done

    for font in "${FONTS[@]}"; do
        if ! pacman -Qi "$font" &>/dev/null; then
            MISSING_PKGS+=("$font")
        fi
    done

    if [ ${#MISSING_PKGS[@]} -gt 0 ]; then
        echo -e "${YELLOW}Missing packages detected: ${MISSING_PKGS[*]}${NC}"
        read -rp "Would you like to install them now with sudo pacman? [y/N]: " confirm
        if [[ "$confirm" =~ ^[Yy]$ ]]; then
            sudo pacman -S --needed "${MISSING_PKGS[@]}"
        else
            echo -e "${YELLOW}Continuing without installing missing packages. Some features may not work.${NC}"
        fi
    else
        echo -e "${GREEN}✓ All core packages and fonts are installed.${NC}"
    fi
fi

# 2. Deploy Configuration Files
echo -e "\n${BLUE}[2/4] Selecting bar theme and deploying configuration files...${NC}"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [ -n "$THEME_OPT" ]; then
    BAR_THEME="$THEME_OPT"
else
    echo -e "Available themes:"
    echo -e "  ${YELLOW}1) yorha${NC}  - Full-width YoRHa OS tactical top bar (default)"
    echo -e "  ${YELLOW}2) island${NC} - Original Apple Dynamic Island 3-pill floating bar"
    read -rp "Choose theme [yorha/island] (default: yorha): " theme_choice
    case "${theme_choice,,}" in
        2|island) BAR_THEME="island" ;;
        *)        BAR_THEME="yorha" ;;
    esac
fi

if [ "$BAR_THEME" != "yorha" ] && [ "$BAR_THEME" != "island" ]; then
    echo -e "${RED}Invalid theme '$BAR_THEME'. Use 'yorha' or 'island'.${NC}"
    exit 1
fi

TARGET_BAR_DIR="$HOME/.config/quickshell/$BAR_THEME"
TARGET_SCRIPTS_DIR="$HOME/.config/hypr/scripts"

# Backup existing bar config if present
if [ -d "$TARGET_BAR_DIR" ]; then
    BACKUP_DIR="$HOME/.config/quickshell/${BAR_THEME}.backup.$(date +%Y%m%d%H%M%S)"
    echo -e "${YELLOW}Existing $BAR_THEME config found. Backing up to: $BACKUP_DIR${NC}"
    mv "$TARGET_BAR_DIR" "$BACKUP_DIR"
fi

mkdir -p "$TARGET_BAR_DIR"
mkdir -p "$TARGET_SCRIPTS_DIR"

# Copy files
cp -r "$REPO_DIR/config/quickshell/$BAR_THEME/"* "$TARGET_BAR_DIR/"
if [ -d "$REPO_DIR/config/hypr/scripts" ]; then
    cp -r "$REPO_DIR/config/hypr/scripts/"* "$TARGET_SCRIPTS_DIR/"
    chmod +x "$TARGET_SCRIPTS_DIR"/*.sh 2>/dev/null || true
fi

echo -e "${GREEN}✓ Config files installed to $TARGET_BAR_DIR${NC}"
echo -e "${GREEN}✓ Helper scripts installed to $TARGET_SCRIPTS_DIR${NC}"

# 3. UI Scaling & Hardware Features
echo -e "\n${BLUE}[3/4] Configuring UI Scale and Hardware Features...${NC}"

# UI Scale Setting
if [ -n "$SCALE_OPT" ]; then
    UI_SCALE="$SCALE_OPT"
else
    read -rp "Enter UI scale factor (e.g. 0.8, 1.0, 1.25) [1.0]: " UI_SCALE
    UI_SCALE="${UI_SCALE:-1.0}"
fi

# Normalize leading dot if entered (e.g. .8 -> 0.8)
if [[ "$UI_SCALE" =~ ^\.[0-9]+$ ]]; then
    UI_SCALE="0$UI_SCALE"
fi

sed -i -E "s/scale:[[:space:]]*[0-9.]+/scale: $UI_SCALE/" "$TARGET_BAR_DIR/Style.qml"
echo -e "${GREEN}✓ UI scale set to $UI_SCALE in Style.qml.${NC}"

# Lenovo Legion Hardware Controls
IS_LEGION=false
if grep -rni "legion" /sys/devices/virtual/dmi/id/ 2>/dev/null | grep -q "legion" || lsmod | grep -q "lenovo_wmi"; then
    IS_LEGION=true
fi

if [ -n "$LEGION_OPT" ]; then
    if [ "$LEGION_OPT" = "enable" ]; then
        ENABLE_LEGION=true
    else
        ENABLE_LEGION=false
    fi
else
    if [ "$IS_LEGION" = true ]; then
        echo -e "${GREEN}✓ Lenovo Legion hardware detected.${NC}"
        PROMPT_DEF="Y"
    else
        PROMPT_DEF="N"
    fi

    read -rp "Enable Lenovo Legion controls (Power profiles, Dual Fan RPM)? [${PROMPT_DEF}/$([ "$PROMPT_DEF" = "Y" ] && echo "n" || echo "y")]: " legion_choice
    legion_choice="${legion_choice:-$PROMPT_DEF}"
    if [[ "$legion_choice" =~ ^[Yy]$ ]]; then
        ENABLE_LEGION=true
    else
        ENABLE_LEGION=false
    fi
fi

if [ "$ENABLE_LEGION" = true ]; then
    echo -e "${GREEN}✓ Lenovo Legion optimization enabled.${NC}"
    sed -i "s/enableLegion:.*/enableLegion: true/" "$TARGET_BAR_DIR/Style.qml"
else
    echo -e "${YELLOW}✓ Lenovo Legion optimization disabled (standard layout).${NC}"
    sed -i "s/enableLegion:.*/enableLegion: false/" "$TARGET_BAR_DIR/Style.qml"
fi

# 4. Instructions for Autostart
echo -e "\n${BLUE}[4/4] Installation Complete!${NC}"
echo -e "${GREEN}====================================================${NC}"
echo -e "To start the ${BAR_THEME} bar right now, run:"
echo -e "  ${YELLOW}qs -p ~/.config/quickshell/${BAR_THEME}${NC}"
echo -e ""
echo -e "To autostart on ${BLUE}Hyprland${NC}:"
echo -e "  If using uwsm:"
echo -e "    ${YELLOW}hl.exec_cmd(\"uwsm app -- qs -p \" .. os.getenv(\"HOME\") .. \"/.config/quickshell/${BAR_THEME}\")${NC} (Lua)"
echo -e "    or in hyprland.conf:"
echo -e "    ${YELLOW}exec-once = uwsm app -- qs -p ~/.config/quickshell/${BAR_THEME}${NC}"
echo -e "  If running standard Hyprland without uwsm:"
echo -e "    ${YELLOW}exec-once = qs -p ~/.config/quickshell/${BAR_THEME}${NC}"
echo -e ""
echo -e "To autostart on ${BLUE}Niri${NC} (in ~/.config/niri/config.kdl):"
echo -e "  ${YELLOW}spawn-at-startup \"qs\" \"-p\" \"$HOME/.config/quickshell/${BAR_THEME}\"${NC}"
echo -e "  or if using uwsm:"
echo -e "  ${YELLOW}spawn-at-startup \"uwsm\" \"app\" \"--\" \"qs\" \"-p\" \"$HOME/.config/quickshell/${BAR_THEME}\"${NC}"
echo -e "${GREEN}====================================================${NC}"
