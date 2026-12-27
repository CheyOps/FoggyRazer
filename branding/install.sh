#!/bin/bash
# Build Foggy Cliff's look from make-art.py and put it into build/overlay/. Zaviya's file names are kept on
# purpose: its scripts refer to them, so only the contents change. Then: tools/deploy-edge.sh
set -euo pipefail
cd "$(dirname "$0")/.."; Z=downloads/src/zaviya; B=branding/out; O=build/overlay
mkdir -p $O; python3 branding/make-art.py
put() { install -D -m"$1" "$2" "$O/$3"; }
# boot animation and Steam's startup and sleep/shutdown movies
docker run --rm --network none -u "$(id -u):$(id -g)" -v "$PWD/branding:/b" -w /b edge-build sh -c 'aarch64-linux-gnu-gcc -Wall -std=gnu11 -O3 -mcpu=cortex-a78 -static -I/usr/include splash/foggy-splash.c -lm -o out/splash-arm64 && aarch64-linux-gnu-strip out/splash-arm64'
gcc -std=gnu11 -O3 -DSCENE="\"$B/scene.bin\"" branding/splash/foggy-splash.c -lm -o $B/splash-pc
V=(-pix_fmt yuv420p -c:v libvpx-vp9 -b:v 0 -crf 26 -row-mt 1 -an)
$B/splash-pc --movie 1600 720 | ffmpeg -loglevel error -y -f rawvideo -pix_fmt rgb24 -s 1600x720 -r 30 -i - "${V[@]}" $B/startup.webm
ffmpeg -nostdin -loglevel error -y -loop 1 -framerate 30 -t 1.2 -i $B/scene.jpg -vf "scale=1602:-2,crop=1600:720,fade=out:st=0.4:d=0.75" "${V[@]}" $B/suspend.webm
put 755 $B/splash-arm64 usr/lib/steamos-arm/zaviya-splash
put 644 $B/scene.bin usr/share/foggy-cliff/scene.bin
U=usr/lib/systemd/user
put 644 branding/foggy-cliff-window.service $U/foggy-cliff-window.service
mkdir -p $O/$U/gamescope-session.service.wants; ln -sfn ../foggy-cliff-window.service $O/$U/gamescope-session.service.wants/foggy-cliff-window.service
put 644 $B/startup.webm usr/share/zaviya/movies/zaviya-startup.webm
put 644 $B/suspend.webm usr/share/zaviya/movies/zaviya-suspend.webm
# logo, icons, wallpaper, desktop start screen, login screen
put 644 $B/logo.svg usr/share/zaviya/logo-white.svg
I=usr/share/icons/hicolor/scalable
for n in zaviya steamos-gamemode; do put 644 $B/icon.svg $I/apps/$n.svg; done
put 644 $B/mark.svg $I/apps/zaviya-mark.svg; put 644 $B/mark.svg $I/places/distributor-logo-steamdeck.svg
put 644 $B/icon-256.png usr/share/pixmaps/zaviya.png
put 644 $B/wallpaper.jpg usr/share/wallpapers/Zaviya/contents/images/3840x2160.jpg
sed 's/"Name": "Zaviya"/"Name": "Foggy Cliff"/g' $Z/branding/plasma/metadata.json > $O/usr/share/wallpapers/Zaviya/metadata.json
for l in vgui vapor vapor.deck; do
  put 644 branding/plasma/Splash.qml usr/share/plasma/look-and-feel/com.valve.$l.desktop/contents/splash/Splash.qml
  put 644 $B/scene.jpg usr/share/plasma/look-and-feel/com.valve.$l.desktop/contents/splash/images/scene.jpg
done
python3 branding/make-colors.py $B/FoggyCliff.colors; put 644 $B/FoggyCliff.colors usr/share/color-schemes/FoggyCliff.colors
# names people see
put 644 branding/VERSION usr/share/foggy-cliff/version
put 644 branding/ABOUT.txt usr/share/foggy-cliff/ABOUT.txt
put 755 branding/os-release-version usr/lib/steamos-arm/os-release-version
echo "look installed into $O"
