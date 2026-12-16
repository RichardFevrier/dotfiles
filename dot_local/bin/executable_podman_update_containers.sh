#!/bin/sh

# Config file located beside this script
scriptDir=$(cd "$(dirname "$0")" && pwd)
configFile="${scriptDir}/images.conf"

if [ ! -r "$configFile" ]; then
    echo "Config file not found or unreadable: ${configFile}" >&2
    exit 1
fi

# The file is read on fd 3 so that commands run inside the loop
# (podman, skopeo, sh -c) cannot consume the remaining config lines from stdin.
while IFS= read -r entry <&3; do
    # Skip empty lines and comments
    case "$entry" in
        ''|'#'*) continue ;;
    esac

    repo=${entry%%|*}
    command_to_run=${entry#*|}

    echo "Checking image: ${repo}"

    local_image_line=$(podman images --digests 2>/dev/null | grep -E "^${repo}")
    if [ -z "$local_image_line" ]; then
        echo "Image not found."
        continue
    fi

    local_digest=$(echo "$local_image_line" | awk '{print $3}')
    image_id=$(echo "$local_image_line" | awk '{print $4}')

    if [ -z "$local_digest" ] || [ -z "$image_id" ]; then
        echo "Could not parse local image details."
        continue
    fi

    echo "Checking remote digest..."

    skopeo_output=$(skopeo inspect "docker://${repo}:latest" 2>/dev/null)
    if [ -z "$skopeo_output" ]; then
        echo "Failed to retrieve remote info for ${repo}. Skipping."
        continue
    fi

    remote_digest=$(echo "$skopeo_output" | grep "Digest" | sed -n '1p' | awk -F'"' '{print $4}')

    echo "Local Digest: ${local_digest}"
    echo "Remote Digest: ${remote_digest}"

    if [ "$local_digest" = "$remote_digest" ]; then
        echo "Image is up to date."
    else
        echo "Digest mismatch! Removing local image..."
        podman rmi "${image_id}" -f

        echo "Running command: ${command_to_run}"
        sh -c "${command_to_run}"
    fi

    echo "---"
done 3< "$configFile"
