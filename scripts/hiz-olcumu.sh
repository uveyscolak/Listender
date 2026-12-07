#!/usr/bin/env bash
# Hız ölçümü: Tests/HizOlcumu altındaki her doğru metinden say -v Yelda ile 16 kHz wav üretir,
# Listender'ın listender-hiz-olcumu komutuyla her sesi tekrar tekrar çözer ve tabloyu stdout'a yazar.
# Kullanım: scripts/hiz-olcumu.sh [Listender ikilisi] [tekrar]
#   varsayılan ikili: /Applications/Listender.app/Contents/MacOS/Listender, varsayılan tekrar: 3
set -euo pipefail

depo="$(cd "$(dirname "$0")/.." && pwd)"
ikili="${1:-/Applications/Listender.app/Contents/MacOS/Listender}"
tekrar="${2:-3}"
ses_klasoru="$depo/.build/hiz-olcumu"

mkdir -p "$ses_klasoru"
for metin in "$depo"/Tests/HizOlcumu/*.txt; do
  ad="$(basename "$metin" .txt)"
  if [ ! "$ses_klasoru/$ad.wav" -nt "$metin" ]; then
    say -v Yelda --file-format=WAVE --data-format=LEI16@16000 -o "$ses_klasoru/$ad.wav" -f "$metin"
  fi
  cp "$metin" "$ses_klasoru/$ad.txt"
done

"$ikili" listender-hiz-olcumu "$ses_klasoru" --tekrar "$tekrar"
