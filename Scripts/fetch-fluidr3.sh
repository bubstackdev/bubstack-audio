#!/bin/sh
# Fetch the exact MIT-licensed FluidR3 GM bank documented in Soundbanks/FluidR3/PROVENANCE.txt
# into the directory given as the first argument (an app's Resources folder).
# The SF2 exceeds GitHub's 100 MB file limit and is intentionally not stored in Git.
# Usage: sh Scripts/fetch-fluidr3.sh <resource-dir>
set -eu

[ $# -eq 1 ] || { printf '%s\n' 'Usage: fetch-fluidr3.sh <resource-dir>' >&2; exit 2; }
resource_dir=$1
destination="$resource_dir/FluidR3_GM.sf2"
source_url='https://github.com/pianobooster/fluid-soundfont/releases/download/v3.1/FluidR3_GM.sf2'
expected_sha256='74594e8f4250680adf590507a306655a299935343583256f3b722c48a1bc1cb0'

verify() {
    [ -f "$1" ] || return 1
    actual_sha256=$(shasum -a 256 "$1" | awk '{print $1}')
    [ "$actual_sha256" = "$expected_sha256" ]
}

if verify "$destination"; then
    printf '%s\n' 'FluidR3 GM is already installed and its SHA256 matches.'
    exit 0
fi

mkdir -p "$resource_dir"
download_path=$(mktemp "$resource_dir/.FluidR3_GM.download.XXXXXX")
trap 'rm -f "$download_path"' EXIT HUP INT TERM

printf '%s\n' 'Downloading FluidR3 GM (148 MB) from the pinned PianoBooster release…'
curl --fail --location --retry 3 --connect-timeout 20 --max-time 600 \
    "$source_url" --output "$download_path"
if ! verify "$download_path"; then
    printf '%s\n' 'Soundbank checksum mismatch. The downloaded file will not be installed.' >&2
    exit 1
fi
mv -f "$download_path" "$destination"
printf '%s\n' 'Installed FluidR3 GM; SHA256 verified. Ship Soundbanks/FluidR3/*.txt with it (attribution and MIT license).'
