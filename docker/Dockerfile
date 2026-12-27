FROM ubuntu:26.04 AS build
RUN apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends \
  ca-certificates git build-essential bc bison flex libssl-dev libelf-dev libdw-dev python3 python3-yaml python3-venv rsync cpio kmod zstd xz-utils lz4 gzip \
  gcc-aarch64-linux-gnu g++-aarch64-linux-gnu device-tree-compiler mkbootimg curl jq unzip erofs-utils file xxd

FROM build AS tools
RUN apt-get update -qq && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends \
  mtools e2fsprogs android-sdk-libsparse-utils busybox-static python3-libfdt
