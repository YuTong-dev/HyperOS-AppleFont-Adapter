#!/system/bin/sh
# HyperOS-AppleFont-Adapter — Clean Uninstall Hook
# All changes are 100% systemless overlays; removing the module restores stock HyperOS fonts on next reboot.
rm -f "${0%/*}/install_info.txt" "${0%/*}/service.log" 2>/dev/null || true
