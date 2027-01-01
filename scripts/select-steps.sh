#!/usr/bin/env bash
# Resolves the `steps`, `skip` and `hestia-gc` inputs into one `<step>=true|false` output per
# step and checks the other fixed-choice inputs, so a typo fails the job instead of being ignored.
set -euo pipefail
shopt -s inherit_errexit 2> /dev/null || true # macOS has bash 3.2, without this option

readonly ALL_STEPS=(free-up-storage install-nix nix-config eval-cache cache cachix direnv)
readonly DISTRIBUTIONS=(nix determinate)
readonly ONLINE_FEATURES_MODES=(true false)
readonly HESTIA_GC_MODES=(true false only)

fail() {
    echo "::error::$1"
    exit 1
}

contains() {
    local needle=$1 item
    shift
    for item in "$@"; do
        if [ "$item" = "$needle" ]; then
            return 0
        fi
    done
    return 1
}

# Fails if any of the steps after the input name $1 isn't a known step.
check_steps() {
    local input=$1 step
    shift
    for step in "$@"; do
        if ! contains "$step" "${ALL_STEPS[@]}"; then
            fail "Unknown step '$step' in '$input', expected one of: ${ALL_STEPS[*]}"
        fi
    done
}

if ! contains "$NIX_DISTRIBUTION" "${DISTRIBUTIONS[@]}"; then
    fail "Unknown nix-distribution '$NIX_DISTRIBUTION', expected one of: ${DISTRIBUTIONS[*]}"
fi

if ! contains "$DETERMINATE_ONLINE_FEATURES" "${ONLINE_FEATURES_MODES[@]}"; then
    fail "Unknown determinate-online-features '$DETERMINATE_ONLINE_FEATURES', expected one of: ${ONLINE_FEATURES_MODES[*]}"
fi

if [ -n "$HESTIA_GC" ] && ! contains "$HESTIA_GC" "${HESTIA_GC_MODES[@]}"; then
    fail "Unknown hestia-gc '$HESTIA_GC', expected one of: ${HESTIA_GC_MODES[*]}"
fi

if [ "$HESTIA_GC" = only ]; then
    # Scheduled runs are always on the default branch, the only cache scope that outlives its branch.
    if [ "$GITHUB_EVENT_NAME" = schedule ] || [ "$GITHUB_REF" = "refs/heads/$DEFAULT_BRANCH" ]; then
        echo "hestia-gc=true" >> "$GITHUB_OUTPUT"
        echo "Running only hestia gc"
    else
        echo "::warning::Skipping hestia gc: not on the default branch ($DEFAULT_BRANCH)"
    fi
    # With no other output set, every other step is skipped.
    exit 0
fi

# Lists are separated by newlines, commas or spaces.
read -ra selected <<< "$(tr ',\r\n' '   ' <<< "$STEPS")"
read -ra skipped <<< "$(tr ',\r\n' '   ' <<< "$SKIP")"
# bash 3.2 treats an empty array as unset.
check_steps steps ${selected[@]+"${selected[@]}"}
check_steps skip ${skipped[@]+"${skipped[@]}"}

if [ "${#selected[@]}" -eq 0 ]; then
    selected=("${ALL_STEPS[@]}")
fi

running=()
for step in "${ALL_STEPS[@]}"; do
    if contains "$step" "${selected[@]}" && ! contains "$step" ${skipped[@]+"${skipped[@]}"}; then
        running+=("$step")
        echo "$step=true" >> "$GITHUB_OUTPUT"
    else
        echo "$step=false" >> "$GITHUB_OUTPUT"
    fi
done

if [ "${#running[@]}" -eq 0 ]; then
    echo "::warning::Every step is skipped, so the action does nothing"
fi
echo "Running: ${running[*]:-nothing} (Nix distribution: $NIX_DISTRIBUTION)"
