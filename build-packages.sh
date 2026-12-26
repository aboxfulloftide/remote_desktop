#!/bin/bash
# Usage: build-packages.sh <patches-dir> [--locked-rdp-lab [--clipboard-trial]] [package...]
set -euo pipefail
patches=$(realpath "${1:?provide the patches directory}")
shift
suffix=+rdphandoff1
if [[ ${1:-} == --locked-rdp-lab ]]; then
  trial=$(realpath "$(dirname "$0")/experiments/locked-rdp")
  suffix=+rdphandoff2~lock7
  shift
fi
if [[ ${1:-} == --clipboard-trial && $suffix != +rdphandoff1 ]]; then
  suffix=+rdphandoff2~lock8
  shift
fi
packages=("$@")
if (( ! $# )); then
  packages=(mutter gdm3 gnome-remote-desktop)
  if [[ $suffix != +rdphandoff1 ]]; then packages+=(gnome-shell); fi
fi

. /etc/os-release
case "${ID}/${VERSION_CODENAME}" in
  ubuntu/noble) [[ $suffix == +rdphandoff1 ]] || exit 1 ;;
  ubuntu/resolute)
    if [[ -d "$patches/resolute" ]]; then patches="$patches/resolute"; fi
    [[ -f "$patches/versions" ]] || { echo 'Missing Resolute patch set' >&2; exit 1; }
    ;;
  *) echo "Unsupported build distribution: $PRETTY_NAME" >&2; exit 1 ;;
esac

build_root=${BUILD_ROOT:-"$HOME/build"}
mkdir -p "$build_root"
build_root=$(realpath "$build_root")
for pkg in "${packages[@]}"; do
  case "$pkg" in
    mutter|gdm3|gnome-remote-desktop)
      patch_file="$patches/$pkg-rdp-session-handoff.patch"
      [[ -r "$patch_file" ]]
      pins=$patches/versions
      ;;
    gnome-shell)
      [[ $suffix != +rdphandoff1 ]] || { echo "GNOME Shell requires --locked-rdp-lab" >&2; exit 1; }
      pins=$trial/versions
      ;;
    *) echo "Unknown package: $pkg" >&2; exit 1 ;;
  esac
  spec=$pkg
  if [[ $VERSION_CODENAME == resolute ]]; then
    version=$(awk -v pkg="$pkg" '$1 == pkg { print $2 }' "$pins")
    [[ -n $version ]]
    spec="$pkg=$version"
  fi
  output="$build_root/$pkg-src"
  if [[ -e $output ]]; then
    echo "Choose a fresh BUILD_ROOT to keep the existing build in $output" >&2
    exit 1
  fi
  staging=$(mktemp -d "$build_root/.$pkg-build.XXXXXX")
  echo "Building $spec in $staging"
  cd "$staging"
  apt-get source --only-source "$spec"
  sources=(*/debian/changelog)
  [[ ${#sources[@]} == 1 && -f ${sources[0]} ]]
  cd "${sources[0]%/debian/changelog}"
  if [[ $VERSION_CODENAME == resolute ]]; then
    [[ $(dpkg-parsechangelog -S Version) == "$version" ]]
  fi
  if [[ $pkg != gnome-shell ]]; then
    patch --batch --forward --fuzz=0 -p1 < "$patch_file"
  fi
  if [[ $suffix != +rdphandoff1 ]]; then
    patch --batch --forward --fuzz=0 -p1 < "$trial/$pkg.patch"
    if [[ $suffix == +rdphandoff2~lock8 && -f "$trial/$pkg-clipboard.patch" ]]; then
      patch --batch --forward --fuzz=0 -p1 < "$trial/$pkg-clipboard.patch"
    fi
  fi
  DEBEMAIL="rdp-handoff@localhost" DEBFULLNAME="rdp-handoff" \
    dch --newversion "$(dpkg-parsechangelog -S Version)$suffix" \
        --distribution "$VERSION_CODENAME" "Local and RDP console session handoff."
  DEB_BUILD_OPTIONS="${DEB_BUILD_OPTIONS:-parallel=$(nproc)}" \
    dpkg-buildpackage -b -uc -us > ../build.log 2>&1 || { tail -40 ../build.log; exit 1; }
  cd "$build_root"
  mv -T "$staging" "$output"
  ls "$output"/*.deb
done
