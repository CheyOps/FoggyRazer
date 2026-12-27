#!/bin/bash
# Build everything: downloads, kernel, system image and boot images. The Edge does not need to be connected.
# The system image is put together in a "privileged" container, because it has to mount disk images.
#   build.sh          everything
#   build.sh image    only the system image and the boot images again, after a change in overlay/ or branding/
set -euo pipefail
cd "$(dirname "$0")/.."
if [ "${1:-all}" = image ]; then tools/prepare.sh device; else tools/prepare.sh all; fi
echo "== look"; branding/install.sh
echo "== system image"
R=(docker run --rm --privileged --network none -v /dev:/dev -v "$PWD:/p" edge-tools)
"${R[@]}" /p/tools/make-base.sh; "${R[@]}" /p/tools/apply-edge.sh
sha256sum build/image/userdata.raw > build/image/userdata.raw.sha256
echo "== boot images"
for v in installer steamos; do tools/mkboot.sh $v; done
echo "== BUILD DONE. Next: README.md, \"Install\""
