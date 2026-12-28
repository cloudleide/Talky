#!/bin/bash
# What the hosted runners do: package, then use the packaged app as far as a machine without a user can.
# The workflow overlaps the parts with cache restores. Without an argument all of them run in order.
set -euo pipefail
cd "$(dirname "$0")"
text="The quick brown fox jumps over the lazy dog."
model=whisper-small-Q8_0.gguf

# The desktop programs and the spoken sentence that the checks need.
setup() {
    mkdir -p target
    if [[ "$(uname -s)" == Linux ]]; then
        sudo DEBS="${DEBS:-}" bash linux-setup.sh
        espeak-ng -v en-us -s 140 -w target/clip.wav "$text"
    else
        powershell -NoProfile -NonInteractive -Command "\$ErrorActionPreference = 'Stop'; Add-Type -AssemblyName System.Speech; \$voice = New-Object System.Speech.Synthesis.SpeechSynthesizer; \$voice.SetOutputToWaveFile('target\\clip.wav', (New-Object System.Speech.AudioFormat.SpeechAudioFormatInfo(22050, 'Sixteen', 'Mono'))); \$voice.Speak('$text'); \$voice.Dispose()"
    fi
}

# Real speech recognition with the smallest catalog model, downloaded and verified by the app itself.
recognize() {
    "$app" --self-test target/clip.wav "$model" quick brown fox
}

# One whole dictation in the tray app: hold the key while a virtual microphone plays the clip,
# then find the transcript in the history and the earlier text back on the clipboard.
dictate() {
    mkdir -p ~/.config/talky
    echo "{\"model\": \"$model\", \"language\": \"en\"}" > ~/.config/talky/config.json
    history=~/.local/share/talky/history.json
    rm -f "$history"
    APP=$app HISTORY=$history dbus-run-session -- xvfb-run -n 91 bash -eu <<'SESSION'
pulseaudio --start --exit-idle-time=-1
pactl load-module module-null-sink sink_name=talky > /dev/null
pactl set-default-sink talky
pactl set-default-source talky.monitor
printf before | xclip -selection clipboard
"$APP" &
trap 'kill $!' EXIT
sleep 1
xdotool keydown Control_R
sleep 0.5
paplay target/clip.wav
sleep 0.5
xdotool keyup Control_R
# The transcript stays on the clipboard only until it has been pasted. See it arrive, then see it go.
pasted=
for _ in $(seq 1200); do
    now=$(xclip -o -selection clipboard 2> /dev/null || true)
    if [[ "${now,,}" == *"quick brown fox"* ]]; then pasted=yes
    elif [[ -n "$pasted" && "$now" == before ]]; then break; fi
    sleep 0.05
done
cat "$HISTORY" ~/.local/share/talky/talky.log 2> /dev/null || true
grep -qi "quick brown fox" "$HISTORY"
test "$pasted" = yes
test "$(xclip -o -selection clipboard)" = before
echo "Dictation from key to history OK"
SESSION
}

# Sends keys, uses the clipboard and shows the tray icon. On Linux these need a display and a session bus.
desktop() {
    if [[ "$(uname -s)" == Linux ]]; then
        dbus-run-session -- xvfb-run -n 90 "$app" --smoke-test --desktop
    else
        "$app" --smoke-test --desktop
    fi
}

check() {
    if [[ "$(uname -s)" == Linux ]]; then
        app=$(echo "$PWD"/target/unpacked/*/talky) models=~/.local/share/talky/models
    else
        app=$(echo target/unpacked/*/talky.exe) models=$LOCALAPPDATA/Talky/models
    fi
    export app
    # Only the first run without a cached model downloads it, before anything else needs it.
    if [[ ! -f "$models/$model" ]]; then recognize; fi
    # The checks mostly wait for keys and speech. Recognition fills those gaps at the lowest priority.
    nice -n 19 "$BASH" "$PWD/ci.sh" recognize > target/recognize.log 2>&1 &
    recognizer=$!
    desktop > target/desktop.log 2>&1 &
    keys=$!
    status=0
    if [[ "$(uname -s)" == Linux ]]; then dictate || status=$?; fi
    wait "$keys" || status=$?
    wait "$recognizer" || status=$?
    cat target/desktop.log target/recognize.log
    return "$status"
}

case "${1:-all}" in
    setup | check | recognize) "$1" ;;
    all) setup; ./package.sh; check ;;
    *) echo "usage: ci.sh [setup | check | recognize]" >&2; exit 1 ;;
esac
