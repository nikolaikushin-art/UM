#!/bin/bash
# Typechecks and runs the iOS assistant/Senis logic on Linux (no Xcode needed).
# Uses the real files from the app (Models, Formatters, L10n, AssistantEngine,
# SenisCore) plus small stand-ins for AppStore/SwiftUI in this folder.
# Usage: SWIFTC=/path/to/swiftc tools/ios-logic-check/run.sh
set -e
HERE=$(cd "$(dirname "$0")" && pwd)
APP=$HERE/../../ios-unique-detailing-ops/UniqueDetailingOps
WORK=$(mktemp -d)
mkdir -p "$WORK/src"
cp "$APP"/Models/*.swift "$APP/Utilities/Formatters.swift" "$APP/Utilities/L10n.swift" \
   "$APP/ViewModels/AssistantEngine.swift" "$APP/ViewModels/SenisCore.swift" "$WORK/src/"
python3 - "$WORK/src" <<'PY'
import re, glob, sys
for p in glob.glob(sys.argv[1] + '/*.swift'):
    s = open(p).read().replace('import SwiftUI', '')
    # Swift 6.0 (Linux) does not accept `nonisolated` on type declarations (6.1+).
    s = re.sub(r'(?m)^(\s*)nonisolated (?=(struct|enum|final class|class|protocol|func|extension) )', r'\1', s)
    s = s.replace('@MainActor var tint: Color', 'var tint: Color')
    open(p, 'w').write(s)
PY
cp "$HERE"/Z*.swift "$WORK/src/"
python3 - "$HERE/../../ios-unique-detailing-ops/UniqueDetailingOpsTests/AssistantNluCasesTests.swift" "$WORK/NluMain.swift" <<'PY'
import re, sys
s = open(sys.argv[1]).read().replace('import Testing\n', '').replace('@testable import UniqueDetailingOps\n', '')
names = re.findall(r'@Test func (case\d+)\(\)', s)
s = re.sub(r'@Test func (case\d+)\(\) \{', r'func \1() { current = "\1"', s).replace('#expect(', 'check(')
s += '\nvar current = ""\nvar failures = 0\nfunc check(_ ok: Bool, line: Int = #line) { if !ok { failures += 1; print("FAIL \\(current) line \\(line)") } }\n'
s += '@main enum Main { static func main() {\n    let t = AssistantNluCasesTests()\n' + ''.join(f'    t.{n}()\n' for n in names)
s += f'    print(failures == 0 ? "SWIFT NLU CASES: ALL PASS ({len(names)})" : "SWIFT NLU: \\(failures) FAILED")\n}} }}\n'
open(sys.argv[2], 'w').write(s)
PY
SWIFTC=${SWIFTC:-swiftc}
"$SWIFTC" -swift-version 5 -typecheck "$WORK"/src/*.swift
for t in "$WORK/NluMain.swift" "$HERE/test/SenisMain.swift" "$HERE/test/WireMain.swift" "$HERE/test/BoardMain.swift"; do
  "$SWIFTC" -swift-version 5 -O "$WORK"/src/*.swift "$t" -o "$WORK/run" && "$WORK/run" | grep -v '^PASS\|^decoded\|^{'
done
