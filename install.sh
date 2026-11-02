#!/usr/bin/env bash
set -e

# Colors for terminal output
RED='\033[0;31m'
GREEN='\033[0;32m'
BLUE='\033[0;34m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

echo -e "${BLUE}====================================================${NC}"
echo -e "${BLUE}   Dynamic Island for Hyprland - Installer          ${NC}"
echo -e "${BLUE}====================================================${NC}"

# Parse Command Line Options
LEGION_OPT=""
for arg in "$@"; do
    case "$arg" in
        --enable-legion|--with-legion)
            LEGION_OPT="enable"
            ;;
        --disable-legion|--no-legion|--without-legion)
            LEGION_OPT="disable"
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
    "wlogout"
    "libnotify"
)

FONTS=(
    "inter-font"
    "ttf-meslo-nerd"
)

if [ "$PKG_MANAGER" = "pacman" ]; then
    echo -e "\n${BLUE}[1/5] Checking system dependencies...${NC}"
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
echo -e "\n${BLUE}[2/5] Deploying configuration files...${NC}"
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TARGET_ISLAND_DIR="$HOME/.config/quickshell/island"
TARGET_SCRIPTS_DIR="$HOME/.config/hypr/scripts"

# Backup existing island config if present
if [ -d "$TARGET_ISLAND_DIR" ]; then
    BACKUP_DIR="$HOME/.config/quickshell/island.backup.$(date +%Y%m%d%H%M%S)"
    echo -e "${YELLOW}Existing island config found. Backing up to: $BACKUP_DIR${NC}"
    mv "$TARGET_ISLAND_DIR" "$BACKUP_DIR"
fi

mkdir -p "$TARGET_ISLAND_DIR"
mkdir -p "$TARGET_SCRIPTS_DIR"

# Copy files
cp -r "$REPO_DIR/config/quickshell/island/"* "$TARGET_ISLAND_DIR/"
cp -r "$REPO_DIR/config/hypr/scripts/"* "$TARGET_SCRIPTS_DIR/"
chmod +x "$TARGET_SCRIPTS_DIR"/*.sh

echo -e "${GREEN}✓ Config files installed to $TARGET_ISLAND_DIR${NC}"
echo -e "${GREEN}✓ Helper scripts installed to $TARGET_SCRIPTS_DIR${NC}"

# 3. Hardware Features & Lenovo Legion Controls
echo -e "\n${BLUE}[3/5] Configuring Hardware Features (Lenovo Legion)...${NC}"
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

    read -rp "Enable Lenovo Legion controls (Power profiles, Touchpad, Dual Fan RPM)? [${PROMPT_DEF}/$([ "$PROMPT_DEF" = "Y" ] && echo "n" || echo "y")]: " legion_choice
    legion_choice="${legion_choice:-$PROMPT_DEF}"
    if [[ "$legion_choice" =~ ^[Yy]$ ]]; then
        ENABLE_LEGION=true
    else
        ENABLE_LEGION=false
    fi
fi

if [ "$ENABLE_LEGION" = true ]; then
    echo -e "${GREEN}✓ Lenovo Legion optimization enabled.${NC}"
    sed -i "s/enableLegion:.*/enableLegion: true/" "$TARGET_ISLAND_DIR/Style.qml"
else
    echo -e "${YELLOW}✓ Lenovo Legion optimization disabled (standard layout).${NC}"
    sed -i "s/enableLegion:.*/enableLegion: false/" "$TARGET_ISLAND_DIR/Style.qml"
fi

# 4. Touchpad Device Auto-Detection
echo -e "\n${BLUE}[4/5] Checking laptop touchpad device...${NC}"
TOUCHPAD_SCRIPT="$TARGET_SCRIPTS_DIR/touchpad-toggle.sh"
if command -v hyprctl &>/dev/null; then
    DETECTED_TP=$(hyprctl devices -j 2>/dev/null | grep -o '"[a-zA-Z0-9_:.-]*touchpad"' | head -1 | tr -d '"' || true)
    if [ -n "$DETECTED_TP" ]; then
        echo -e "${GREEN}✓ Detected touchpad device: $DETECTED_TP${NC}"
        sed -i "s|DEV=\".*\"|DEV=\"$DETECTED_TP\"|" "$TOUCHPAD_SCRIPT"
        sed -i "s|name = \\\"[^\"]*touchpad\\\"|name = \\\"$DETECTED_TP\\\"|" "$TARGET_ISLAND_DIR/ControlIsland.qml"
    else
        echo -e "${YELLOW}Note: No active touchpad detected, keeping default device profile.${NC}"
    fi
fi

# 5. Instructions for Autostart
echo -e "\n${BLUE}[5/5] Installation Complete!${NC}"
echo -e "${GREEN}====================================================${NC}"
echo -e "To start the Dynamic Island right now, run:"
echo -e "  ${YELLOW}qs -p ~/.config/quickshell/island${NC}"
echo -e ""
echo -e "To autostart on ${BLUE}Hyprland${NC}:"
echo -e "  If using uwsm:"
echo -e "    ${YELLOW}hl.exec_cmd(\"uwsm app -- qs -p \" .. os.getenv(\"HOME\") .. \"/.config/quickshell/island\")${NC} (Lua)"
echo -e "    or in hyprland.conf:"
echo -e "    ${YELLOW}exec-once = uwsm app -- qs -p ~/.config/quickshell/island${NC}"
echo -e "  If running standard Hyprland without uwsm:"
echo -e "    ${YELLOW}exec-once = qs -p ~/.config/quickshell/island${NC}"
echo -e ""
echo -e "To autostart on ${BLUE}Niri${NC} (in ~/.config/niri/config.kdl):"
echo -e "  ${YELLOW}spawn-at-startup \"qs\" \"-p\" \"$HOME/.config/quickshell/island\"${NC}"
echo -e "  or if using uwsm:"
echo -e "  ${YELLOW}spawn-at-startup \"uwsm\" \"app\" \"--\" \"qs\" \"-p\" \"$HOME/.config/quickshell/island\"${NC}"
echo -e "${GREEN}====================================================${NC}"
