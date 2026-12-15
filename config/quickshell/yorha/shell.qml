// YoRHa OS Tactical Top Bar for Hyprland / Niri / KDE
// run with:  qs -p ~/Documents/qs-bar-local/qs-bar/config/quickshell/island
import Quickshell

ShellRoot {
    Variants {
        model: Quickshell.screens
        delegate: TopBar {}
    }
    Variants {
        model: Quickshell.screens
        delegate: DrawerHost {}
    }
    Variants {
        model: Quickshell.screens
        delegate: PowerOverlay {}
    }
}
