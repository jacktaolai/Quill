#!/bin/zsh
set -eu
cd "${0:A:h:h}"
mkdir -p .build
sdk=/Library/Developer/CommandLineTools/SDKs/MacOSX26.sdk
if [[ -d "$sdk" ]]; then export SDKROOT="$sdk"; fi
swiftc Sources/Proof.swift Tests/Tests.swift -o .build/test
.build/test
swiftc Sources/{Follow,Target,Workspace,Proof}.swift Tests/NativeComposition.swift -o .build/composition
.build/composition
swiftc -D TESTING Sources/*.swift Tests/Smoke.swift Tests/RangeTests.swift -o .build/Smoke
.build/Smoke --smoke
