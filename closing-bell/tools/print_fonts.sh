#!/bin/sh
# Build the engraved desktop faces without modifying the H5 type families.
set -eu
cd "$(dirname "$0")/../game"
cache=${1:-../build/font-sources}
mkdir -p "$cache" fonts
chars=$(mktemp)
trap 'rm -f "$chars"' EXIT
cat ./*.gd data/*.json > "$chars"
source_asset() {
    if ! test -f "$cache/$1"; then
        curl -fsSL "https://raw.githubusercontent.com/google/fonts/main/ofl/$2" -o "$cache/$1"
    fi
    printf '%s  %s\n' "$3" "$cache/$1" | shasum -a 256 -c -
}
source_asset serif.ttf 'notoserifsc/NotoSerifSC%5Bwght%5D.ttf' 050080d9255a86808f2945bffac582b31ef32bc36411ce29563b4961670c66f9
source_asset serif-license.txt notoserifsc/OFL.txt 5e0da210fb04058a8c0087985d2d456b931c2579811a49655721d3cf0c36b6d6
source_asset serifkr.ttf 'notoserifkr/NotoSerifKR%5Bwght%5D.ttf' 11f8d5de6f1b79195efba3828aaa2ec95c1178f5ae976fb23c8d53250a9938f3
source_asset serifkr-license.txt notoserifkr/OFL.txt 5e0da210fb04058a8c0087985d2d456b931c2579811a49655721d3cf0c36b6d6
source_asset latin.ttf 'notoserif/NotoSerif%5Bwdth,wght%5D.ttf' 4d8e6761424656867019081a1a01336f3cb086982682698714054fc33f782713
source_asset latin-license.txt notoserif/OFL.txt cee9892f9f0cc8fe882c9e9537ee6a89621d86ee7ceaf70b02e2b2b1c25c061a
for style in serif serifkr latin; do
    cp "$cache/$style-license.txt" "fonts/LICENSE-$style.txt"
    pyftsubset "$cache/$style.ttf" --text-file="$chars" --unicodes='U+0020-007E,U+00A0-024F,U+0400-04FF' \
        --output-file="fonts/press_$style.ttf" --no-recalc-timestamp --name-IDs='*'
done
