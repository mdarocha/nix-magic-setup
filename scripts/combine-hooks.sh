#!/usr/bin/env bash
# Nix runs a single post-build-hook, but hestia and Cachix each set one in their own file on
# NIX_USER_CONF_FILES, where the first file wins. Registers a hook that runs all of them.
set -euo pipefail
shopt -s inherit_errexit 2> /dev/null || true # macOS has bash 3.2, without this option

IFS=: read -ra conf_files <<< "${NIX_USER_CONF_FILES:-}"

hooks=()
for conf_file in ${conf_files[@]+"${conf_files[@]}"}; do
    if [ -f "$conf_file" ]; then
        while IFS= read -r hook; do
            hooks+=("$hook")
        done < <(sed -nE 's/^post-build-hook *= *//p' "$conf_file")
    fi
done

# Cachix sets no hook when it only pulls.
if [ "${#hooks[@]}" -lt 2 ]; then
    echo "${#hooks[@]} post-build hook(s) set, nothing to combine"
    exit 0
fi

hook_dir="$RUNNER_TEMP/nix-magic-setup/hooks"
mkdir -p "$hook_dir"

{
    echo "#!/bin/sh"
    printf '"%s"\n' "${hooks[@]}"
    # A failing post-build-hook fails the build.
    echo "exit 0"
} > "$hook_dir/post-build-hook"
chmod +x "$hook_dir/post-build-hook"

echo "post-build-hook = $hook_dir/post-build-hook" > "$hook_dir/nix.conf"
echo "NIX_USER_CONF_FILES=$hook_dir/nix.conf:$NIX_USER_CONF_FILES" >> "$GITHUB_ENV"
echo "Combined post-build hooks: ${hooks[*]}"
