#!/bin/bash
set -euo pipefail
apt-get update -qq
apt-get install -y -qq libasound2-dev dbus xvfb espeak-ng pulseaudio xdotool xclip
