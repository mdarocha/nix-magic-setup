#!/usr/bin/env bash
# Installs Determinate Nix without telemetry or FlakeHub. determinate-nix-action can't do that: it
# always checks in with Determinate Systems, and logs in to FlakeHub if the job has `id-token: write`.
set -euo pipefail

readonly KVM_UDEV_RULES=/etc/udev/rules.d/99-nix-magic-setup-kvm.rules
# Also turns off Nix's Sentry crash reports.
readonly TELEMETRY_VARIABLE=DETSYS_IDS_TELEMETRY

# NixOS VM tests need it.
allow_kvm() {
    if [ ! -e /dev/kvm ] || [ -w /dev/kvm ]; then
        return
    fi
    echo 'KERNEL=="kvm", GROUP="kvm", MODE="0666", OPTIONS+="static_node=kvm"' | sudo tee "$KVM_UDEV_RULES" > /dev/null
    sudo udevadm control --reload-rules
    sudo udevadm trigger --name-match=kvm
}

echo "$TELEMETRY_VARIABLE=disabled" >> "$GITHUB_ENV"
# Later entries take precedence.
printf '%s\n' "$HOME/.nix-profile/bin" /nix/var/nix/profiles/default/bin /usr/local/bin >> "$GITHUB_PATH"

if [ -e /nix/receipt.json ]; then
    echo "Nix is already installed"
    exit 0
fi

arch=x86_64
if [ "$RUNNER_ARCH" = ARM64 ]; then
    arch=aarch64
fi

# The daemon doesn't see the job's environment, so its service manager has to set the variable.
if [ "$RUNNER_OS" = macOS ]; then
    platform=$arch-darwin
    sudo launchctl setenv "$TELEMETRY_VARIABLE" disabled
else
    platform=$arch-linux
    sudo systemctl set-environment "$TELEMETRY_VARIABLE=disabled"
    allow_kvm
fi

installer="$RUNNER_TEMP/nix-installer"
curl --fail --silent --show-error --location --retry 3 --output "$installer" \
    "https://install.determinate.systems/nix/tag/$INSTALLER_VERSION/nix-installer-$platform"
chmod +x "$installer"

# Determinate's flake registry and NIX_PATH get nixpkgs from FlakeHub, so use upstream Nix's.
NIX_INSTALLER_EXTRA_CONF="access-tokens = ${GITHUB_SERVER_URL#https://}=$GITHUB_TOKEN
trusted-users = root $(id -un)
flake-registry = https://channels.nixos.org/flake-registry.json
nix-path = nixpkgs=flake:nixpkgs"
export NIX_INSTALLER_EXTRA_CONF
export NIX_INSTALLER_DIAGNOSTIC_ENDPOINT=""
"$installer" install --determinate --no-confirm
