#!/bin/sh
# POSIX-compliant wrapper for podman to simulate "nginx, nginx_1..." naming
# Usage: ./podman_run_auto_name.sh nginx:latest ...other args...
set -e

if [ $# -eq 0 ]; then
    echo "Usage: $0 <image> [podman options] [-- container args]"
    exit 1
fi

IMAGE_ARG="$1"
shift

# Extract base name from image (e.g. "nginx:latest" -> "nginx", "registry/nginx:latest" -> "nginx")
if echo "$IMAGE_ARG" | grep -q ':'; then
    BASE_NAME=$(echo "$IMAGE_ARG" | sed 's/:.*//' | sed 's|.*/||')
else
    BASE_NAME=$(echo "$IMAGE_ARG" | sed 's|.*/||')
fi

# Sanitize: keep only alphanumeric, hyphens and underscores to avoid grep regex injection
BASE_NAME=$(echo "$BASE_NAME" | tr -cd 'A-Za-z0-9_-')

if [ -z "$BASE_NAME" ]; then
    echo "Error: could not derive a valid container name from image '$IMAGE_ARG'" >&2
    exit 1
fi

# Check whether a given name is already in use (exact match)
check_name() {
    podman ps -a --format "{{.Names}}" | grep -qx "$1"
}

# 1. Try the base name first (e.g. "nginx")
if ! check_name "$BASE_NAME"; then
    FINAL_NAME="$BASE_NAME"
else
    # 2. Try incrementing suffixes: "nginx_1", "nginx_2", ...
    COUNTER=1
    FINAL_NAME=""
    while [ -z "$FINAL_NAME" ]; do
        CANDIDATE="${BASE_NAME}_${COUNTER}"
        if ! check_name "$CANDIDATE"; then
            FINAL_NAME="$CANDIDATE"
        fi
        COUNTER=$((COUNTER + 1))
    done
fi

# Rebuild the argument list without ever flattening it into a string,
# so every argument (including multi-line ones) keeps its exact quoting:
#   <podman options> --name NAME IMAGE <container args>
# Each argument is taken off the front and re-appended in order; the
# "--name NAME IMAGE" part is injected where "--" was.
count=$#
sep_found=0
while [ "$count" -gt 0 ]; do
    arg="$1"
    shift
    count=$((count - 1))
    if [ "$sep_found" -eq 0 ] && [ "$arg" = "--" ]; then
        sep_found=1
        set -- "$@" --name "$FINAL_NAME" "$IMAGE_ARG"
        continue
    fi
    set -- "$@" "$arg"
done

# No "--" given: there are no container args, so name + image go last
if [ "$sep_found" -eq 0 ]; then
    set -- "$@" --name "$FINAL_NAME" "$IMAGE_ARG"
fi

exec podman run "$@"
