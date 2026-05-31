#!/bin/bash

# Installation script for HP OMEN RGB Keyboard udev rules & CLI tool
# This allows non-root users to control RGB keyboard settings

set -e

echo "Installing HP OMEN RGB Keyboard udev rules and setting up CLI permissions..."

# Check if running as root
if [ "$EUID" -ne 0 ]; then
    echo "Please run as root (use sudo)"
    exit 1
fi

# Get the actual user (in case of sudo)
if [ -n "$SUDO_USER" ]; then
    REAL_USER="$SUDO_USER"
else
    REAL_USER="$USER"
fi

# Install udev rules
echo "Installing udev rules to /etc/udev/rules.d/..."
cp 99-omen-rgb-keyboard.rules /etc/udev/rules.d/
chmod 644 /etc/udev/rules.d/99-omen-rgb-keyboard.rules

# Reload udev rules
echo "Reloading udev rules..."
udevadm control --reload-rules
udevadm trigger

# Re-apply sysfs ownership if the device is already present (no reboot needed)
OMEN_SYSFS="/sys/devices/platform/omen-rgb-keyboard"
if [ -d "$OMEN_SYSFS/rgb_zones" ]; then
    echo "Refreshing permissions on $OMEN_SYSFS/rgb_zones ..."
    udevadm trigger -c bind "$OMEN_SYSFS" 2>/dev/null || udevadm trigger "$OMEN_SYSFS"
    udevadm settle -t 5
    # Synthetic events may not re-run RUN on all systems; chgrp now while we are root.
    chgrp input "$OMEN_SYSFS"/rgb_zones/* 2>/dev/null || true
fi
if [ -d "$OMEN_SYSFS/fan" ]; then
    echo "Refreshing permissions on $OMEN_SYSFS/fan ..."
    chgrp input "$OMEN_SYSFS"/fan/* 2>/dev/null || true
fi

# We search common binary paths or check the current directory for the tool.
CLI_PATH=$(which omen-rgb-keyboard-cli 2>/dev/null || true)

if [ -z "$CLI_PATH" ] && [ -f "./omen-rgb-keyboard-cli" ]; then
    # If it's compiled in the current folder but not globally installed yet,
    # let's copy it to a standard local binary folder first.
    echo "Found omen-rgb-keyboard-cli in the current directory. Installing to /usr/local/bin..."
    cp ./omen-rgb-keyboard-cli /usr/local/bin/
    CLI_PATH="/usr/local/bin/omen-rgb-keyboard-cli"
fi

if [ -n "$CLI_PATH" ]; then
    echo "Updating permissions for $CLI_PATH..."
    # Assign the binary to the 'input' group
    chgrp input "$CLI_PATH"
    # Ensure it's executable by the owner and the group
    chmod 755 "$CLI_PATH"
else
    echo "⚠️ Warning: 'omen-rgb-keyboard-cli' binary not found in PATH or current directory."
    echo "Make sure to compile/move it to /usr/local/bin before running your scripts."
fi
# -------------------------------------------------------------------------

# Add user to input group if not already a member
if ! groups "$REAL_USER" | grep -q "\binput\b"; then
    echo "Adding user '$REAL_USER' to 'input' group..."
    usermod -aG input "$REAL_USER"
    USER_ADDED_TO_GROUP=1
else
    echo "User '$REAL_USER' is already a member of 'input' group"
    USER_ADDED_TO_GROUP=0
fi

echo ""
echo "✓ udev rules and CLI permissions installed successfully!"
echo ""

# Print usage instructions
if [ $USER_ADDED_TO_GROUP -eq 1 ]; then
    echo "IMPORTANT: You've been added to the 'input' group."
    echo "You need to log out and log back in for the changes to take effect."
    echo ""
    echo "Alternatively, you can use this command to activate the group in the current shell:"
    echo "  newgrp input"
    echo ""
fi

echo "After logging back in (or using 'newgrp input'), you can control the RGB keyboard without sudo:"
echo ""
echo "Examples (Sysfs):"
echo "  echo 'rainbow' | tee /sys/devices/platform/omen-rgb-keyboard/rgb_zones/animation_mode"
echo "  echo 'FF0000' | tee /sys/devices/platform/omen-rgb-keyboard/rgb_zones/all"
if [ -n "$CLI_PATH" ]; then
    echo ""
    echo "Examples (CLI Tool):"
    echo "  omen-rgb-keyboard-cli --mode rainbow"
    echo "  omen-rgb-keyboard-cli --zone 0 --color FF0000"
fi
echo ""
