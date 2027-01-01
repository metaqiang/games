#!/bin/sh
# Rebuild the bundled Chinese subsets. The desktop and web builds use the
# checked-in assets and never need to download anything at launch.
set -eu
cd "$(dirname "$0")/../game"
cache=${1:-../build/font-sources}
mkdir -p "$cache" fonts
tmp=$(mktemp)
trap 'rm -f "$tmp"' EXIT
cat ./*.gd data/*.json >"$tmp"
if test -f ../h5/h5_mobile.json; then cat ../h5/h5_mobile.json >>"$tmp"; fi

fetch_source() {
    path=$1
    digest=$2
    url=$3
    if ! test -f "$path"; then
        curl --fail --location --silent --show-error "$url" -o "$path"
    fi
    printf '%s  %s\n' "$digest" "$path" | shasum -a 256 -c -
}

make_font() {
    style=$1
    family=$2
    url="https://raw.githubusercontent.com/google/fonts/main/ofl/noto${style}sc"
    fetch_source "$cache/$style.ttf" "$3" "$url/Noto${family}SC%5Bwght%5D.ttf"
    fetch_source "$cache/$style-license.txt" "$4" "$url/OFL.txt"
    cp "$cache/$style-license.txt" "fonts/LICENSE-$style.txt"
    pyftsubset "$cache/$style.ttf" --text-file="$tmp" --unicodes="U+0020-007E" \
        --output-file="fonts/$style.ttf" --no-recalc-timestamp --name-IDs='*'
}

make_font sans Sans a3041811a78c361b1de50f953c805e0244951c21c5bd412f7232ef0d899af0da \
    1c05c68c34f9708415aada51f17e1b0092d2cea709bf4a94cd38114f9e73d7d9
make_font serif Serif 050080d9255a86808f2945bffac582b31ef32bc36411ce29563b4961670c66f9 \
    5e0da210fb04058a8c0087985d2d456b931c2579811a49655721d3cf0c36b6d6

# Ark Pixel is the existing OFL font bundled with the game. Keep its
# kana and other non-SC glyphs available on devices without CJK system fonts.
pyftsubset fallback.ttf --text-file="$tmp" --unicodes="U+0020-007E,U+00A0-024F,U+0400-04FF,U+3040-30FF" \
    --output-file="fonts/ark.ttf" --no-recalc-timestamp --name-IDs='*'

kr_url="https://raw.githubusercontent.com/google/fonts/main/ofl/notosanskr"
fetch_source "$cache/kr.ttf" 194018e6b2b293a7964f037b25c0249ce1418bc9ab3c971060a03aa57861e252 "$kr_url/NotoSansKR%5Bwght%5D.ttf"
fetch_source "$cache/kr-license.txt" 1c05c68c34f9708415aada51f17e1b0092d2cea709bf4a94cd38114f9e73d7d9 "$kr_url/OFL.txt"
cp "$cache/kr-license.txt" fonts/LICENSE-kr.txt
pyftsubset "$cache/kr.ttf" --text-file="$tmp" --output-file="fonts/kr.ttf" --no-recalc-timestamp --name-IDs='*'
