#!/usr/bin/env bash
# Ganti nama tampilan "HushThreads" menjadi "Threads+" (atau nama lain) dengan aman.
#
#   bash rename-hushthreads.sh                  dry-run: hanya daftar file, tidak mengubah apa pun
#   bash rename-hushthreads.sh --apply          jalankan perubahan (nama baru: Threads+)
#   bash rename-hushthreads.sh "Nama Lain" --apply
#   EXCLUDE_TESTS=1 bash rename-hushthreads.sh --apply     tanpa menyentuh file test
#
# Jalankan dari root repo SysAdminDoc/HushThreads (atau fork-nya). Butuh bash, git, perl, python3.
set -euo pipefail

NEW="Threads+"; MODE=""
for arg in "$@"; do
  case "$arg" in
    --apply) MODE="--apply" ;;
    *)       NEW="$arg" ;;
  esac
done

# Nama baru: huruf/angka/spasi dan + _ . - saja; tidak boleh diawali angka atau berspasi di tepi.
# (Karakter seperti $ \ " ' & # ditolak agar aman di Java/Kotlin/TSV/perl.)
[[ "$NEW" =~ ^[A-Za-z][A-Za-z0-9\ +_.-]*$ && "$NEW" != *" " ]] \
  || { echo "Nama tidak valid: '$NEW'. Pakai huruf/angka/spasi dan + _ . - saja."; exit 1; }
[[ -f scripts/gen-l10n.py && -d extensions/threads ]] || { echo "Jalankan dari root repo HushThreads."; exit 1; }
git diff --quiet && git diff --cached --quiet || { echo "Commit atau stash perubahanmu dulu."; exit 1; }
if git grep -qF -- "$NEW" -- extensions patches/src README.md; then
  echo "Peringatan: teks '$NEW' sudah ada di repo; verifikasi otomatis jadi kurang tepat. Lanjut dengan hati-hati."
fi

# Hanya kata HushThreads yang berdiri sendiri. Dilewati: nama class (HushThreadsPause, ...),
# URL repo (.../HushThreads), kunci manifest (HushThreads-Source-*, HushThreads-Input-*),
# dan baris Copyright (dicek oleh test header lisensi).
RX='(?<![/A-Za-z0-9_.])HushThreads(?![A-Za-z0-9_]|-(?:Source|Input)-)'

mapfile -t FILES < <(git ls-files extensions patches/src README.md \
  | grep -E '\.(java|kt|tsv|md)$' | grep -v 'L10nTranslations.*\.java$' \
  | { [[ "${EXCLUDE_TESTS:-0}" == 1 ]] && grep -v '/test/' || cat; } \
  | xargs grep -lP "$RX" 2>/dev/null || true)

echo "Ganti: HushThreads  ->  $NEW"
echo "File yang akan diubah: ${#FILES[@]}"
{ for f in "${FILES[@]}"; do printf '%4d  %s\n' "$(grep -cP "$RX" "$f")" "$f"; done | sort -rn | head -15; } || true
if [[ ${#FILES[@]} -gt 15 ]]; then echo "  ... (tampilan dibatasi 15 teratas)"; fi
[[ "$MODE" == "--apply" ]] || { echo; echo "Dry-run selesai. Tambahkan --apply untuk menjalankan."; exit 0; }

SLUG="${NEW//+/plus}"; BRANCH="rename-$(printf '%s' "$SLUG" | tr -c 'A-Za-z0-9\n' '-' | sed 's/-*$//')"
git switch -c "$BRANCH" >/dev/null
NEW="$NEW" perl -pi -e 's#'"$RX"'#$ENV{NEW}#g unless /Copyright/' "${FILES[@]}"
python3 scripts/gen-l10n.py      # buat ulang L10nTranslations.java dari file .tsv

echo; echo "== Verifikasi: hanya nama yang berubah? =="
norm() { NEW="$NEW" perl -pe 'BEGIN{$n=$ENV{NEW}} s/\Q$n\E|HushThreads/@@/g'; }
BAD=0
for f in $(git diff --name-only); do
  if [[ "$f" == *L10nTranslations*.java ]]; then   # hasil generate: urutan kunci boleh berubah
    diff -q <(norm < "$f" | sort) <(git show "HEAD:$f" | norm | sort) >/dev/null || { echo "BEDA SELAIN NAMA: $f"; BAD=1; }
  else
    diff -q <(norm < "$f") <(git show "HEAD:$f" | norm) >/dev/null || { echo "BEDA SELAIN NAMA: $f"; BAD=1; }
  fi
done
[[ $BAD -eq 0 ]] && echo "OK: semua perubahan hanya penggantian nama"
echo; echo "== Sisa kemunculan lama di file yang diproses (harus kosong, selain baris Copyright) =="
git grep -nP "$RX" -- extensions patches/src README.md ':!*L10nTranslations*' | grep -v Copyright | head -10 || true
git diff --stat | tail -1
echo; echo "Branch: $BRANCH. Langkah berikut: ./gradlew build (test ikut berjalan) lalu patch ulang APK."