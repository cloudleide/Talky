#!/bin/bash
# Installs what building and checking need. Downloaded packages stay in $DEBS, which CI caches for one runner image.
set -euo pipefail
debs=${DEBS:-/var/cache/talky-debs}
mkdir -p "$debs/partial"
if ! ls "$debs"/*.deb > /dev/null 2>&1; then
    apt-get update -qq
    # Recommended extras include rtkit. Unpacked but not set up, it makes PulseAudio wait 75 seconds for an answer.
    apt-get install -y -qq --no-install-recommends --download-only -o Dir::Cache::archives="$debs" \
        libasound2-dev libasound2-plugins dbus xvfb xauth espeak-ng pulseaudio pulseaudio-utils xdotool xclip
fi
rm -rf "$debs/partial" "$debs/lock"
# A throwaway runner needs the files and not the package records. Unpacking takes a second, installing eight.
find "$debs" -name '*.deb' -print0 | xargs -0 -P 4 -n 1 bash -euo pipefail -c \
    'dpkg-deb --fsys-tarfile "$0" | tar -x -C / --keep-directory-symlink'
ldconfig
