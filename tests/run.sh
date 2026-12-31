#!/bin/sh
# Mac 上跑 Shared 里纯 Foundation 部分的单元测试：sh tests/run.sh
set -e
cd "$(dirname "$0")/.."
mkdir -p tests/build
clang -fobjc-arc -Wall -Wextra -Wno-unused-parameter -Werror -framework Foundation -IShared -Itests \
    Shared/XRKReport.m tests/*.m -o tests/build/xrktests
tests/build/xrktests
