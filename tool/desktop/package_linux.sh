#!/bin/bash
# Packs build/linux/x64/release/bundle for Ubuntu and Fedora. Used by build.sh.
set -euo pipefail
version=$1
root=$(cd "$(dirname "$0")/../.." && pwd)
work=$root/build/desktop-cache/work-linux/package
rm -rf "$work"

# The same files for both.
tree=$work/tree
mkdir -p "$tree/usr/lib" "$tree/usr/bin" "$tree/usr/share/applications" \
  "$tree/usr/share/icons" "$tree/usr/share/doc/warhouse"
cp -r "$root/build/linux/x64/release/bundle" "$tree/usr/lib/warhouse"
ln -s ../lib/warhouse/warhouse "$tree/usr/bin/warhouse"
cp "$root/linux/com.warhouse.app.desktop" "$tree/usr/share/applications/"
cp -r "$root/linux/icons/hicolor" "$tree/usr/share/icons/"
cp "$root/build/desktop-cache/native/linux/LICENSES.txt" "$tree/usr/share/doc/warhouse/copyright"
strip "$tree/usr/lib/warhouse/warhouse"
find "$tree" -type d -exec chmod 755 {} +
find "$tree" -type f -exec chmod 644 {} +
chmod 755 "$tree/usr/lib/warhouse/warhouse"

summary='Poker, blackjack and The Truce, alone or with friends'
deb=$work/deb
cp -r "$tree" "$deb"
mkdir "$deb/DEBIAN"
cat > "$deb/DEBIAN/control" <<END
Package: warhouse
Version: $version
Section: games
Priority: optional
Architecture: amd64
Maintainer: War House
Installed-Size: $(du -sk "$tree" | cut -f1)
Depends: libc6 (>= 2.34), libstdc++6, libgtk-3-0t64 | libgtk-3-0, libepoxy0, libegl1, libgles2, libgl1
Recommends: libpulse0
Description: $summary
 Play Texas Hold'em against computer opponents, with friends on the same
 network or over the internet, blackjack against the house, and The Truce.
END
dpkg-deb --root-owner-group -Zxz --build "$deb" "$root/releases/WarHouse-$version-ubuntu-amd64.deb"

mkdir -p "$work/rpm"
cat > "$work/warhouse.spec" <<END
Name: warhouse
Version: $version
Release: 1
Summary: $summary
License: Proprietary
BuildArch: x86_64
# Opened while running, so rpm does not see them.
Requires: libglvnd-egl, libglvnd-gles
Recommends: pulseaudio-libs
# These belong to the game and are not for others.
%global __provides_exclude_from ^/usr/lib/warhouse/.*\$
%global __requires_exclude ^lib(flutter_linux_gtk|app|warhouse_native)\\\\.so.*\$
%global _build_id_links none
%global debug_package %{nil}
%global __strip /bin/true
%description
Play Texas Hold'em against computer opponents, with friends on the same
network or over the internet, blackjack against the house, and The Truce.
%install
cp -a $tree/. %{buildroot}/
%files
/usr/bin/warhouse
/usr/lib/warhouse
%doc /usr/share/doc/warhouse
/usr/share/applications/com.warhouse.app.desktop
/usr/share/icons/hicolor/*/apps/com.warhouse.app.png
END
rpmbuild -bb --quiet --define "_topdir $work/rpm" --define '_binary_payload w9.xzdio' \
  "$work/warhouse.spec"
cp "$work"/rpm/RPMS/x86_64/*.rpm "$root/releases/WarHouse-$version-fedora-x86_64.rpm"
