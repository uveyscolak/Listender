#!/usr/bin/env bash
# Kontrol betiği (Swift). Kod Yazdırma Yöntemi'nin Makine sözleşmesini uygular.
# Kullanım: scripts/kontrol.sh hizli [dosyalar...]   ya da   scripts/kontrol.sh tam
# Bütün adımlar koşar; kalan adımlar sonda adıyla yazılır; hepsi geçtiyse 0, biri kaldıysa 1 ile çıkar.
# Kalıp taraması: hizli kipte yalnız eklenen satırlara bakar ve kırar; tam kipte bütün alanı sayar, kırmaz.
# KONTROL_HARIC ortam değişkeni: testten dışarıda bırakılacak testlerin ad deseni (swift test --skip).
# Merkez kopya: /Volumes/DEPO/2. BEYİN/.claude/kontrolSablonlari/kontrol-swift.sh

export LC_ALL=en_US.UTF-8

SABLON_KLASORU="/Volumes/DEPO/2. BEYİN/.claude/kontrolSablonlari"
KALIP_DOSYASI="$SABLON_KLASORU/kaliplar.txt"
OZEL_DOSYASI="$SABLON_KLASORU/ozelKontroller.sh"
TARAMA_KOKLERI=""
KOD_UZANTILARI="swift"
DOSYA_SATIR_SINIRI=800
ATLANDI=3

kip="${1:-}"
case "$kip" in
  hizli|tam) shift ;;
  *) echo "Kullanım: scripts/kontrol.sh hizli [dosyalar...] | scripts/kontrol.sh tam" >&2; exit 1 ;;
esac

depo_koku="$(git -C "$(dirname "$0")" rev-parse --show-toplevel 2>/dev/null)"
if [ -z "$depo_koku" ]; then
  echo "Hata: betik bir git deposunun içinde değil" >&2
  exit 1
fi
cd "$depo_koku" || exit 1

gecici="$(mktemp -d "${TMPDIR:-/tmp}/kontrol.XXXXXX")"
trap 'rm -rf "$gecici"' EXIT

# ---------- Dosya listeleri ----------

var_olanlar() {
  while IFS= read -r yol; do
    yol="${yol#./}"
    yol="${yol#"$depo_koku"/}"
    [ -n "$yol" ] && [ -f "$yol" ] && printf '%s\n' "$yol"
  done | sort -u
}

depo_listesi="$gecici/depo.txt"
git -c core.quotepath=off ls-files -co --exclude-standard | var_olanlar > "$depo_listesi"

degisen_listesi="$gecici/degisen.txt"
{
  git -c core.quotepath=off diff --name-only HEAD 2>/dev/null
  git -c core.quotepath=off ls-files --others --exclude-standard
} | var_olanlar > "$degisen_listesi"

aday_listesi="$gecici/aday.txt"
if [ "$kip" = hizli ]; then
  if [ "$#" -gt 0 ]; then
    printf '%s\n' "$@" | var_olanlar > "$aday_listesi"
  else
    cp "$degisen_listesi" "$aday_listesi"
  fi
elif [ -z "$TARAMA_KOKLERI" ]; then
  cp "$depo_listesi" "$aday_listesi"
else
  : > "$aday_listesi"
  for kok in $TARAMA_KOKLERI; do
    grep -E "^${kok}" "$depo_listesi" >> "$aday_listesi"
  done
fi

# Dosya listesini uzantıya ve belirteçlere göre süzer (stdin -> stdout).
# $1: "ts,tsx" ya da "*"; $2: "-" ya da virgüllü belirteçler. "test" test dosyası, "scripts" scripts/ altı,
# başka bir belirteç yolun içinde geçen metindir; başında "+" olan belirteç "yalnız bunlar" demektir.
dosya_suz() {
  awk -v uzantilar="$1" -v belirtecler="$2" '
    function testmi(y) { return (y ~ /\.(test|spec)(-yardimci)?\.[A-Za-z]+$/ || y ~ /(^|\/)(test|tests|__tests__|Tests)\// || y ~ /(^|\/)test_[^\/]*\.py$/) }
    function uyar(y, b) { if (b == "test") return testmi(y); if (b == "scripts") return (y ~ /^scripts\//); return index(y, b) > 0 }
    BEGIN { nu = split(uzantilar, U, ","); nb = (belirtecler == "-") ? 0 : split(belirtecler, B, ",") }
    {
      y = $0
      if (y ~ /^\.githooks\// || y == "scripts/kontrol.sh") next
      if (y ~ /(^|\/)(node_modules|\.next|dist|build)\// || y ~ /(package-lock\.json|\.lock|\.min\.js)$/) next
      if (uzantilar != "*") {
        n = split(y, P, "."); e = (n > 1) ? P[n] : ""; tamam = 0
        for (i = 1; i <= nu; i++) if (U[i] == e) tamam = 1
        if (!tamam) next
      }
      dahil_var = 0; dahil_tamam = 0
      for (i = 1; i <= nb; i++) {
        b = B[i]
        if (substr(b, 1, 1) == "+") { dahil_var = 1; if (uyar(y, substr(b, 2))) dahil_tamam = 1 }
        else if (uyar(y, b)) next
      }
      if (dahil_var && !dahil_tamam) next
      print y
    }'
}

listeyle_kostur() {
  # $1: liste dosyası; kalanı komut. Dosyaları komutun sonuna ekler.
  local liste="$1"; shift
  tr '\n' '\0' < "$liste" | xargs -0 "$@"
}

# ---------- Adımlar ----------

adim_bicim() {
  echo "atlandı: Swift için biçim adımı yok"
  return $ATLANDI
}

adim_lint() {
  if ! command -v swiftlint >/dev/null 2>&1; then echo "atlandı: kurulu değil"; return $ATLANDI; fi
  if [ "$kip" = tam ]; then swiftlint lint --strict; return $?; fi
  dosya_suz "swift" "-" < "$aday_listesi" > "$gecici/lint.txt"
  if [ ! -s "$gecici/lint.txt" ]; then echo "atlandı: denetlenecek dosya yok"; return $ATLANDI; fi
  listeyle_kostur "$gecici/lint.txt" swiftlint lint --strict
}

adim_kalip() {
  # hizli: yalnız bu değişiklikle eklenen satırlardaki eşleşme sayılır ve "kaldirir" kontrolü kırar.
  # tam: bütün tarama alanı taranır, sayılır ve listelenir; kontrolü kırmaz (bilgi).
  if [ ! -f "$KALIP_DOSYASI" ]; then echo "atlandı: kalıp dosyası yok ($KALIP_DOSYASI)"; return $ATLANDI; fi

  local bulgular="$gecici/bulgular.tsv" liste="$gecici/kalip-liste.txt" ham="$gecici/kalip-ham.txt"
  local seviye kural uzantilar belirtecler desen olumsuz kaynak bayrak arac yol
  : > "$bulgular"
  if command -v rg >/dev/null 2>&1; then arac=rg; else arac=grep; fi

  while IFS=$'\t' read -r seviye kural uzantilar belirtecler desen olumsuz; do
    case "$seviye" in kaldirir|uyarir) ;; *) continue ;; esac

    kaynak="$aday_listesi"
    if [ "$kip" = tam ]; then
      case "$belirtecler" in *+*) kaynak="$depo_listesi" ;; esac
    fi
    dosya_suz "$uzantilar" "$belirtecler" < "$kaynak" > "$liste"
    [ -s "$liste" ] || continue

    bayrak=""
    case "$desen" in "(?i)"*) bayrak="-i"; desen="${desen:4}" ;; esac

    if [ "$arac" = rg ]; then
      listeyle_kostur "$liste" rg --no-config -n --no-heading --with-filename $bayrak -e "$desen" -- > "$ham" 2>/dev/null
    else
      listeyle_kostur "$liste" grep -HnIE $bayrak -e "$desen" -- > "$ham" 2>/dev/null
    fi
    if [ -n "$olumsuz" ]; then
      grep -vE -e "$olumsuz" "$ham" > "$ham.2"
      mv "$ham.2" "$ham"
    fi
    awk -v s="$seviye" -v k="$kural" '{ gsub(/\t/, " "); print s "\t" k "\t" substr($0, 1, 220) }' "$ham" >> "$bulgular"
  done < "$KALIP_DOSYASI"

  if [ -f "$OZEL_DOSYASI" ]; then
    # shellcheck source=/dev/null
    . "$OZEL_DOSYASI"
    ozel_kontroller "$kip" "$aday_listesi" "$depo_listesi" >> "$bulgular"
  else
    echo "Not: özel kontrol dosyası yok, yalnız kalıp satırları tarandı ($OZEL_DOSYASI)"
  fi

  # GV-01: sır kalıbına uyan satırın metni çıktıya düşmez; yalnız dosya:satır ve kural yazılır.
  # Sabit desenler bölünerek yazılır, yoksa bu satır kendi taramasına takılır.
  perl -i -pe 'if (/^([^\t]*\t([^\t]*)\t)(.*?:\d+:)(.*?)(\t\d+)?$/) { my ($on, $kural, $yer, $metin, $son) = ($1, $2, $3, $4, $5 // "");
    if ($kural =~ /GV-01/ || $metin =~ /sk_l[i]ve_|eyJhbGci[O]i|-----BEG[I]N/ || $metin =~ /(api[_-]?key|secret|token|password|passwd|sifre|parola|service_role)["\x27]?\s*[:=]\s*["\x27][^"\x27 ]{12,}/i) {
      $_ = "$on$yer sır deseni (değer gizlendi)$son\n"; } }' "$bulgular"

  if [ "$kip" = hizli ]; then
    # Eklenen satırlar: izlenen dosyada git diff -U0 HEAD'in + satırları, izlenmeyen dosyada bütün satırlar (*).
    local eklenen="$gecici/eklenen.tsv"
    : > "$eklenen"
    while IFS= read -r yol; do
      if git cat-file -e "HEAD:$yol" 2>/dev/null; then
        git diff -U0 HEAD -- "$yol" | awk -v y="$yol" '/^@@/ {
          split($3, a, ","); bas = substr(a[1], 2) + 0; adet = (a[2] == "") ? 1 : a[2] + 0
          for (i = 0; i < adet; i++) print y "\t" (bas + i) }' >> "$eklenen"
      else
        printf '%s\t*\n' "$yol" >> "$eklenen"
      fi
    done < "$aday_listesi"
    awk -F'\t' -v OFS='\t' '
      NR == FNR { if ($2 == "*") tum[$1] = 1; else satir[$1 "\t" $2] = 1; next }
      {
        if (!match($3, /:[0-9]+:/)) next
        dosya = substr($3, 1, RSTART - 1); bas = substr($3, RSTART + 1, RLENGTH - 2) + 0
        bitis = ($4 == "") ? bas : $4 + 0
        if (dosya in tum) { print; next }
        for (n = bas; n <= bitis; n++) if ((dosya "\t" n) in satir) { print; next }
      }' "$eklenen" "$bulgular" > "$bulgular.2"
    mv "$bulgular.2" "$bulgular"
  fi

  bulgu_yaz() {
    awk -F'\t' -v s="$1" '$1 == s { if (index($3, "(değer gizlendi)") && match($3, /:[0-9]+:/)) print "  " substr($3, 1, RSTART + RLENGTH - 2) " · " $2 " · sır deseni (değer gizlendi)"; else print "  " $2 "  " $3 }' "$bulgular"
  }
  local kaldiran uyaran
  kaldiran=$(awk -F'\t' '$1 == "kaldirir"' "$bulgular" | wc -l | tr -d ' ')
  uyaran=$(awk -F'\t' '$1 == "uyarir"' "$bulgular" | wc -l | tr -d ' ')

  if [ "$kip" = tam ]; then
    echo "Tam kipte kalıp taraması bilgidir, kontrolü kırmaz; kıran kural yalnız hizli kipte eklenen satırlarda uygulanır."
  else
    echo "Yalnız bu değişiklikle eklenen satırlar sayıldı."
  fi
  if [ "$kaldiran" -gt 0 ]; then
    echo "Kıran eşleşmeler ($kaldiran):"
    bulgu_yaz kaldirir
  fi
  if [ "$uyaran" -gt 0 ]; then
    echo "Uyarılar, inceleyici bakar ($uyaran):"
    bulgu_yaz uyarir
  fi
  echo "Kural başına eşleşme:"
  if [ -s "$bulgular" ]; then
    awk -F'\t' '{ print $1 " " $2 }' "$bulgular" | sort | uniq -c | sort -rn | sed 's/^/  /'
  else
    echo "  eşleşme yok"
  fi

  if [ "$kip" = tam ]; then
    kalip_ozeti="kalıp: $kaldiran kıran, $uyaran uyarı (tam kipte bilgi)"
    return 0
  fi
  kalip_ozeti="kalıp: $kaldiran kıran, $uyaran uyarı (eklenen satırlarda)"
  [ "$kaldiran" -eq 0 ]
}

adim_turkce_yol() {
  local bulunan
  if [ "$kip" = tam ]; then
    bulunan=$(git -c core.quotepath=off ls-files | grep -E '[çğıöşüÇĞİÖŞÜ]')
  else
    # Hızlı kipte yalnız bu değişikliğin dosyaları; eski Türkçe adlı dosya her turu kilitlemesin.
    bulunan=$(grep -E '[çğıöşüÇĞİÖŞÜ]' "$aday_listesi" || true)
  fi
  if [ -n "$bulunan" ]; then
    echo "Türkçe karakterli yol var (DV-13):"
    printf '%s\n' "$bulunan" | sed 's/^/  /'
    return 1
  fi
  echo "Türkçe karakterli yol yok"
}

adim_boyut() {
  local liste="$gecici/boyut.txt" yol satir eski sonuc=0
  if [ "$kip" = tam ]; then
    # Tam kipte bütün tarama alanı sayılır ve listelenir; kontrol kırılmaz (bilgi).
    local sayi=0
    dosya_suz "$KOD_UZANTILARI,css" "-" < "$aday_listesi" > "$liste"
    while IFS= read -r yol; do
      satir=$(wc -l < "$yol" | tr -d ' ')
      [ "$satir" -gt "$DOSYA_SATIR_SINIRI" ] || continue
      echo "Bilgi (OK-09): $yol $satir satır"
      sayi=$((sayi + 1))
    done < "$liste"
    boyut_ozeti="$DOSYA_SATIR_SINIRI satır üstü dosya: $sayi (tam kipte bilgi)"
    echo "$boyut_ozeti"
    return 0
  fi
  dosya_suz "$KOD_UZANTILARI,css" "-" < "$aday_listesi" > "$liste"
  while IFS= read -r yol; do
    satir=$(wc -l < "$yol" | tr -d ' ')
    [ "$satir" -gt "$DOSYA_SATIR_SINIRI" ] || continue
    eski=$(git show "HEAD:$yol" 2>/dev/null | wc -l | tr -d ' ')
    if [ "$eski" -gt "$DOSYA_SATIR_SINIRI" ]; then
      echo "Uyarı (OK-09): $yol $satir satır; önceden de $DOSYA_SATIR_SINIRI satırı geçiyordu, Standart borçlarına yazılır"
    else
      echo "Kaldı (OK-09): $yol $satir satır; bu değişiklik dosyayı $DOSYA_SATIR_SINIRI satırın üstüne çıkardı"
      sonuc=1
    fi
  done < "$liste"
  echo "Not: fonksiyon başına 100 satır sınırını inceleyici elle denetler"
  return $sonuc
}

derleme_kaldi=""

# Uygulama ve testler tek seferde derlenir; ayrı `swift build` ve `swift test` birbirinin derlemesini geçersiz
# kılıp her koşuda iki kez derliyordu (2026-12-12, Arıza 34).
# Komut satırı araçlarının kendi Testing kitaplığını kullanan pakette test makrosu eklentisi ara sıra bulunmuyor;
# eklentinin yolu bu yüzden açıkça verilir. Kitaplığı bağımlılık olarak alan paket kendi makrosunu derler.
adim_derleme() {
  local eklenti="$(xcode-select -p 2>/dev/null)/usr/lib/swift/host/plugins/testing" ekler=""
  if [ -d "$eklenti" ] && ! grep -q "swift-testing" Package.swift 2>/dev/null; then
    ekler="-Xswiftc -plugin-path -Xswiftc $eklenti"
  fi
  # shellcheck disable=SC2086
  if [ -f Package.swift ]; then swift build --build-tests $ekler || derleme_kaldi=1; [ -z "$derleme_kaldi" ]; return $?; fi
  if ls -d ./*.xcodeproj >/dev/null 2>&1; then xcodebuild build -quiet; return $?; fi
  echo "atlandı: Package.swift ya da .xcodeproj yok"
  return $ATLANDI
}

# Adı "canli" geçen test dosyası canlı servise dokunur; kontrol betiğinde koşmaz, yalnız elle çalıştırılır.
canli_testleri_yaz() {
  local canlilar
  canlilar=$(grep -E "$1" "$depo_listesi")
  if [ -n "$canlilar" ]; then
    echo "Atlanan canlı test dosyaları:"
    printf '%s\n' "$canlilar" | sed 's/^/  /'
    test_ozeti="canlı testler atlandı (elle: swift test --filter <ad>): $(printf '%s\n' "$canlilar" | wc -l | tr -d ' ') dosya"
  fi
}

adim_test() {
  local hedefler hedef sonuc=0
  if [ ! -f Package.swift ]; then echo "atlandı: Package.swift yok, swift test koşmaz"; return $ATLANDI; fi
  if [ -n "$derleme_kaldi" ]; then echo "atlandı: derleme kaldı, eski derlemeyle test koşmaz"; return $ATLANDI; fi
  canli_testleri_yaz '(^|/)[^/]*[Cc]anli[^/]*\.swift$'
  if [ "$kip" = tam ]; then swift test --skip-build --skip "[Cc]anli" ${KONTROL_HARIC:+--skip "$KONTROL_HARIC"}; return $?; fi
  hedefler=$(dosya_suz "swift" "-" < "$aday_listesi" | awk -F/ '($1 == "Sources" || $1 == "Tests") && NF > 2 { h = $2; sub(/Tests$/, "", h); print h }' | sort -u)
  if [ -z "$hedefler" ]; then echo "atlandı: ilgili hedef yok"; return $ATLANDI; fi
  for hedef in $hedefler; do
    swift test --skip-build --filter "$hedef" --skip "[Cc]anli" ${KONTROL_HARIC:+--skip "$KONTROL_HARIC"} || sonuc=1
  done
  return $sonuc
}

# ---------- Koşturucu ----------

gecen=""; kalan=""; atlanan=""; kalip_ozeti=""; boyut_ozeti=""; test_ozeti=""
ekle() { if [ -z "$1" ]; then printf '%s' "$2"; else printf '%s, %s' "$1" "$2"; fi; }

adim() {
  local ad="$1" islev="$2" bas sure kod
  echo
  echo "=== $ad ==="
  bas=$(date +%s)
  "$islev"
  kod=$?
  sure=$(( $(date +%s) - bas ))
  case "$kod" in
    0) echo "--- $ad: geçti ($sure sn)"; gecen=$(ekle "$gecen" "$ad") ;;
    "$ATLANDI") echo "--- $ad: atlandı"; atlanan=$(ekle "$atlanan" "$ad") ;;
    *) echo "--- $ad: KALDI (çıkış $kod, $sure sn)"; kalan=$(ekle "$kalan" "$ad") ;;
  esac
}

echo "Kontrol ($kip): $(basename "$depo_koku"), $(wc -l < "$aday_listesi" | tr -d ' ') dosya taranacak"

adim "biçim" adim_bicim
adim "lint (swiftlint)" adim_lint
adim "kalıp taraması" adim_kalip
adim "Türkçe karakterli yol" adim_turkce_yol
adim "dosya boyutu" adim_boyut
adim "derleme (swift build ya da xcodebuild)" adim_derleme
if [ "$kip" = tam ]; then
  adim "testler (swift test)" adim_test
else
  adim "ilgili testler (swift test --filter)" adim_test
fi

echo
echo "=== Özet ($kip) ==="
echo "Geçen: ${gecen:-yok}"
echo "Atlanan: ${atlanan:-yok}"
[ -n "$kalip_ozeti" ] && echo "Özet satırı: $kalip_ozeti"
[ -n "$boyut_ozeti" ] && echo "Özet satırı: $boyut_ozeti"
[ -n "$test_ozeti" ] && echo "Özet satırı: $test_ozeti"
if [ -n "$kalan" ]; then
  echo "Kalan adımlar: $kalan"
  exit 1
fi
echo "Bütün adımlar geçti"
exit 0
