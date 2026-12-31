# Shared by the shell scripts. Run from the project folder.

# Downloads the speech engine's source and the speech model into Vendor/. Does nothing if they are already there.
fetch_tinyasr() {
  local commit work m
  commit=$(tr -d '[:space:]' < scripts/tinyasr-commit.txt)
  if [ "$(cat Vendor/tinyasr/COMMIT 2>/dev/null)" = "$commit" ] &&
    [ -s Vendor/Models/en-ru-uk.tzf ] && [ -s Vendor/Models/silero_vad.onnx ]; then return; fi
  echo "Downloading the speech engine and model (about 35 MB)..."
  work=$(mktemp -d)
  # Only the needed files: the whole repository holds models for 75 languages, over 1 GB.
  # Git checks every file against the pinned commit, so a damaged or changed download fails here.
  git init -q "$work"
  git -C "$work" remote add origin https://github.com/dkaraush/tinyasr.git
  git -C "$work" config remote.origin.promisor true
  git -C "$work" config remote.origin.partialclonefilter blob:none
  git -C "$work" sparse-checkout set --no-cone /Cargo.toml /src/ /include/ /LICENSE \
    /models/en-ru-uk.tzf.gz /models/silero_vad.onnx.gz
  git -C "$work" fetch -q --depth 1 --filter=blob:none origin "$commit"
  git -C "$work" checkout -q FETCH_HEAD
  mkdir -p Vendor/Models
  for m in en-ru-uk.tzf silero_vad.onnx; do gunzip -c "$work/models/$m.gz" > "Vendor/Models/$m"; done
  rm -rf Vendor/tinyasr
  mkdir -p Vendor/tinyasr
  cp -R "$work/Cargo.toml" "$work/LICENSE" "$work/src" "$work/include" Vendor/tinyasr/
  cp "$work/LICENSE" Vendor/TinyASR-LICENSE
  # Written last, so that an interrupted run starts over.
  echo "$commit" > Vendor/tinyasr/COMMIT
  rm -rf "$work"
}

# What TinyASR needs: more on Intel and AMD processors, where it uses newer instructions.
case "$(uname -m)" in arm64 | aarch64) RUST_MINOR=85 ;; *) RUST_MINOR=89 ;; esac

rust_is_new_enough() {
  "$@" --version 2>/dev/null | awk -v minor="$RUST_MINOR" '{split($2,v,"."); ok=(v[1]>1 || v[2]>=minor)} END {exit !ok}'
}

# Runs cargo; an older default toolchain falls back to nightly.
run_cargo() {
  if rust_is_new_enough cargo; then cargo "$@"; else cargo +nightly "$@"; fi
}
