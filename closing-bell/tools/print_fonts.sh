#!/bin/sh
# Build the desktop game faces without modifying the H5 type families.
# - Latin / Extended Latin / Cyrillic: Playfair Display (SIL OFL 1.1)
# - CJK (SC / TC / JA): LXGW WenKai Regular & Medium (SIL OFL 1.1)
# - Korean: Gowun Batang Regular & Bold (SIL OFL 1.1)
# - CRT 16px dot-matrix CJK/Kana/Cyrillic: ZhengGeDianHei-16 (SIL OFL 1.1)
set -eu
cd "$(dirname "$0")/../game"
cache=${1:-../build/font-sources}
mkdir -p "$cache" fonts
chars=$(mktemp)
trap 'rm -f "$chars"' EXIT
cat ./*.gd data/*.json > "$chars"

fetch_asset() {
    if ! test -f "$cache/$1"; then
        curl -fsSL "$2" -o "$cache/$1"
    fi
}

fetch_asset playfair.ttf 'https://raw.githubusercontent.com/google/fonts/main/ofl/playfairdisplay/PlayfairDisplay%5Bwght%5D.ttf'
fetch_asset playfair-license.txt 'https://raw.githubusercontent.com/google/fonts/main/ofl/playfairdisplay/OFL.txt'
fetch_asset wenkai-regular.ttf 'https://github.com/lxgw/LxgwWenKai/releases/download/v1.530/LXGWWenKai-Regular.ttf'
fetch_asset wenkai-medium.ttf 'https://github.com/lxgw/LxgwWenKai/releases/download/v1.530/LXGWWenKai-Medium.ttf'
fetch_asset wenkai-license.txt 'https://raw.githubusercontent.com/lxgw/LxgwWenKai/main/OFL.txt'
fetch_asset gowun-regular.ttf 'https://raw.githubusercontent.com/google/fonts/main/ofl/gowunbatang/GowunBatang-Regular.ttf'
fetch_asset gowun-bold.ttf 'https://raw.githubusercontent.com/google/fonts/main/ofl/gowunbatang/GowunBatang-Bold.ttf'
fetch_asset gowun-license.txt 'https://raw.githubusercontent.com/google/fonts/main/ofl/gowunbatang/OFL.txt'
fetch_asset zhengge16.ttf 'https://github.com/yzdnn/ZhengGeDianHei-16/releases/download/v1.1.0/ZhengGeDianHei-16.ttf'
fetch_asset zhengge16-license.txt 'https://raw.githubusercontent.com/yzdnn/ZhengGeDianHei-16/main/OFL.txt'

cp "$cache/playfair-license.txt" fonts/LICENSE-latin.txt
pyftsubset "$cache/playfair.ttf" --text-file="$chars" \
    --unicodes='U+0020-007E,U+00A0-024F,U+0400-04FF,U+2010-2027,U+2190-2193,U+25C6,U+2726' \
    --layout-features='*' --output-file=fonts/press_latin.ttf --no-recalc-timestamp --name-IDs='*'

cp "$cache/wenkai-license.txt" fonts/LICENSE-serif.txt
pyftsubset "$cache/wenkai-regular.ttf" --text-file="$chars" \
    --unicodes='U+0020-007E,U+00A0-024F,U+0400-04FF,U+3000-30FF' \
    --output-file=fonts/press_serif.ttf --no-recalc-timestamp --name-IDs='*'
pyftsubset "$cache/wenkai-medium.ttf" --text-file="$chars" \
    --unicodes='U+0020-007E,U+00A0-024F,U+0400-04FF,U+3000-30FF' \
    --output-file=fonts/press_serif_bold.ttf --no-recalc-timestamp --name-IDs='*'

cp "$cache/gowun-license.txt" fonts/LICENSE-serifkr.txt
pyftsubset "$cache/gowun-regular.ttf" --text-file="$chars" --unicodes='U+0020-007E' \
    --output-file=fonts/press_serifkr.ttf --no-recalc-timestamp --name-IDs='*'
pyftsubset "$cache/gowun-bold.ttf" --text-file="$chars" --unicodes='U+0020-007E' \
    --output-file=fonts/press_serifkr_bold.ttf --no-recalc-timestamp --name-IDs='*'

cp "$cache/zhengge16-license.txt" fonts/LICENSE-crt16.txt
pyftsubset "$cache/zhengge16.ttf" --text-file="$chars" \
    --unicodes='U+0020-007E,U+0400-04FF,U+3000-30FF' \
    --output-file=fonts/crt_pixel_16.ttf --no-recalc-timestamp --name-IDs='*'
