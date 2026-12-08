#!/bin/zsh
set -euo pipefail
project_root="${0:A:h:h}"
cd "$project_root"

if [[ $# -gt 1 || ($# -eq 1 && "$1" != "--developer-id") ]]; then
  print -u2 "Usage: ./scripts/build-app.sh [--developer-id]"
  exit 2
fi

if [[ $# -eq 1 ]]; then
  : "${SNOWY_CODESIGN_IDENTITY:?Set a Developer ID Application signing identity.}"
  release_sign=(--force --sign "$SNOWY_CODESIGN_IDENTITY" --options runtime --timestamp)
  if [[ -n "${SNOWY_CODESIGN_KEYCHAIN:-}" ]]; then
    release_sign+=(--keychain "$SNOWY_CODESIGN_KEYCHAIN")
  fi
fi

if [[ "$(uname -s)" != "Darwin" ]]; then
  print -u2 "Snowy builds on macOS only."
  exit 1
fi

if [[ -L "$project_root/build" ]]; then
  print -u2 "Refusing a redirected build directory. Use a real build/ directory in this checkout."
  exit 1
fi

app_dir="$project_root/build/Snowy.app"
if [[ -e "$app_dir" || -L "$app_dir" ]]; then
  if [[ -L "$app_dir" || ! -d "$app_dir" || ! -f "$app_dir/Contents/Info.plist" ]] \
    || [[ "$(plutil -extract CFBundleIdentifier raw "$app_dir/Contents/Info.plist" 2>/dev/null || true)" != "app.snowy.desktop" ]]; then
    print -u2 "Refusing to replace a bundle not identified as Snowy in build/."
    exit 1
  fi
fi

mkdir -p "$project_root/build"
staging_dir="$(mktemp -d "$project_root/build/.Snowy-build.XXXXXX")"
trap 'rm -rf "$staging_dir"' EXIT

swift_flags=()
swift_env=()

# Work around mismatched stale modulemap/private-interface files left behind by partial CLT updates.
clt_swift_include="/Library/Developer/CommandLineTools/usr/include/swift"
if [[ -f "$clt_swift_include/module.modulemap" && -f "$clt_swift_include/bridging.modulemap" ]]; then
  : > "$staging_dir/empty.modulemap"
  cat > "$staging_dir/clt-vfs.yaml" <<EOF
version: 0
roots:
  - name: $clt_swift_include
    type: directory
    contents:
      - name: module.modulemap
        type: file
        external-contents: $staging_dir/empty.modulemap
      - name: bridging
        type: file
        external-contents: $clt_swift_include/bridging
      - name: bridging.modulemap
        type: file
        external-contents: $clt_swift_include/bridging.modulemap
EOF
  swift_flags+=(
    -Xswiftc -vfsoverlay -Xswiftc "$staging_dir/clt-vfs.yaml"
    -Xswiftc -Xcc -Xswiftc -ivfsoverlay -Xswiftc -Xcc -Xswiftc "$staging_dir/clt-vfs.yaml"
  )
fi

clt_pm_dir="/Library/Developer/CommandLineTools/usr/lib/swift/pm"
clt_pd_mod="$clt_pm_dir/ManifestAPI/PackageDescription.swiftmodule"
if [[ -f "$clt_pd_mod/x86_64-apple-macos.private.swiftinterface" \
   && -f "$clt_pd_mod/x86_64-apple-macos.swiftinterface" ]] \
   && grep -q "public enum SwiftVersion" "$clt_pd_mod/x86_64-apple-macos.private.swiftinterface" \
   && grep -q "public enum SwiftLanguageMode" "$clt_pd_mod/x86_64-apple-macos.swiftinterface"; then
  shim_pm="$staging_dir/swiftpm-libs"
  mkdir -p "$shim_pm/ManifestAPI/PackageDescription.swiftmodule"
  ln -sfn "$clt_pm_dir/ManifestAPI/libPackageDescription.dylib" "$shim_pm/ManifestAPI/libPackageDescription.dylib"
  ln -sfn "$clt_pm_dir/ManifestAPI/CompilerPluginSupport.swiftmodule" "$shim_pm/ManifestAPI/CompilerPluginSupport.swiftmodule"
  for file in x86_64-apple-macos.swiftinterface arm64-apple-macos.swiftinterface x86_64-apple-macos.swiftdoc arm64-apple-macos.swiftdoc; do
    ln -sfn "$clt_pd_mod/$file" "$shim_pm/ManifestAPI/PackageDescription.swiftmodule/$file"
  done
  for item in PluginAPI SwiftBuild.framework XCBuild.framework llbuild; do
    ln -sfn "$clt_pm_dir/$item" "$shim_pm/$item"
  done
  swift_env+=(SWIFTPM_CUSTOM_LIBS_DIR="$shim_pm")
fi

arm_triple="arm64-apple-macosx14.0"
x86_triple="x86_64-apple-macosx14.0"

env "${swift_env[@]}" swift build --disable-sandbox -c release --triple "$arm_triple" "${swift_flags[@]}" --product Snowy
arm_bin_dir="$(env "${swift_env[@]}" swift build --disable-sandbox -c release --triple "$arm_triple" --show-bin-path)"

env "${swift_env[@]}" swift build --disable-sandbox -c release --triple "$x86_triple" "${swift_flags[@]}" --product Snowy
x86_bin_dir="$(env "${swift_env[@]}" swift build --disable-sandbox -c release --triple "$x86_triple" --show-bin-path)"

staged_app="$staging_dir/Snowy.app"
mkdir -p "$staged_app/Contents/MacOS" "$staged_app/Contents/Resources"
staged_binary="$staged_app/Contents/MacOS/Snowy"
lipo -create "$arm_bin_dir/Snowy" "$x86_bin_dir/Snowy" -output "$staged_binary"
cp "$project_root/App/Info.plist" "$staged_app/Contents/Info.plist"

runtime_paths="$(otool -l "$staged_binary" | awk '/cmd LC_RPATH$/ { getline; getline; sub(/^[[:space:]]*path /, ""); sub(/ \(offset [0-9]+\)$/, ""); print }')"
while IFS= read -r runtime_path; do
  case "$runtime_path" in
    ''|/usr/lib/swift) ;;
    *) install_name_tool -delete_rpath "$runtime_path" "$staged_binary" ;;
  esac
done <<< "$runtime_paths"

if xcrun -sdk macosx --find metal >/dev/null 2>&1 && xcrun -sdk macosx --find metallib >/dev/null 2>&1; then
  mkdir -p "$project_root/.build/shaders"
  xcrun -sdk macosx metal -mmacosx-version-min=14.0 -c \
    "$project_root/Sources/Snowy/Shaders/Snow.metal" -o "$project_root/.build/shaders/Snow.air"
  xcrun -sdk macosx metallib "$project_root/.build/shaders/Snow.air" \
    -o "$staged_app/Contents/Resources/Snow.metallib"
else
  # CommandLineTools-only environments compile Snow.metal via Metal at launch.
  cp "$project_root/Sources/Snowy/Shaders/Snow.metal" "$staged_app/Contents/Resources/Snow.metal"
fi

if [[ -f "$staging_dir/clt-vfs.yaml" ]]; then
  swift -vfsoverlay "$staging_dir/clt-vfs.yaml" -Xcc -ivfsoverlay -Xcc "$staging_dir/clt-vfs.yaml" \
    "$project_root/scripts/render-install-art.swift" icns "$staged_app/Contents/Resources/Snowy.icns"
else
  swift "$project_root/scripts/render-install-art.swift" icns "$staged_app/Contents/Resources/Snowy.icns"
fi

if [[ $# -eq 1 ]]; then
  codesign "${release_sign[@]}" "$staged_app"
  codesign --verify --strict -R='anchor apple generic and certificate leaf[field.1.2.840.113635.100.6.1.13] exists' "$staged_app"
else
  codesign --force --sign - "$staged_app"
fi
codesign --verify --deep --strict "$staged_app"

rm -rf "$app_dir"
mv "$staged_app" "$app_dir"
print "Built Universal $app_dir ($(lipo -archs "$app_dir/Contents/MacOS/Snowy"))"
