#!/usr/bin/env python3
"""Fails if iOS, Android and web disagree on the price list or the Studio sections.

Run from the repository root:  python3 tools/check_consistency.py
"""
import json
import re
import sys

IOS_ASSET = {"bmw_x5_detailing_studio": "bmw", "mercedes_benz_c_class_sedan": "mercedes",
             "audi_q7_detailing_studio": "audi", "porsche_cayenne_detailing_bay": "porsche",
             "toyota_camry_detailing": "toyota"}


def read(path):
    with open(path, encoding="utf-8") as handle:
        return handle.read()


def web_services():
    block = re.search(r"export const seedServices: ServiceItem\[\] = \[(.*?)\n\];", read("web-unique-detailing-ops/src/lib/priceList.ts"), re.S).group(1)
    return [(int(m[1]), json.loads(m[2]), int(m[3].replace("_", "")), float(m[4]), tuple(json.loads("[" + m[5] + "]")), m[6], None if m[7] == "null" else int(m[7]))
            for m in re.finditer(r'id: fixedID\("5e10", (\d+)\),\s*name: (".*?"),\s*price: ([\d_]+),\s*hours: ([\d.]+),\s*steps: \[(.*?)\],\s*assetName: "(\w*)",\s*repeatMonths: (\w+)', block, re.S)]


def android_services():
    block = re.search(r"val services: List<ServiceItem> = listOf\((.*?)\n    \)", read("android-unique-detailing-ops/app/src/main/java/com/rork/uniquedetailingopsandroid/data/SeedData.kt"), re.S).group(1)
    return [(int(m[1]), json.loads(m[2]), int(m[3].replace("_", "")), float(m[4]), tuple(json.loads("[" + m[5] + "]")), m[6], int(m[7]) if m[7] else None)
            for m in re.finditer(r'fixedID\("5e10", (\d+)\), (".*?"), ([\d_]+), ([\d.]+),\s*listOf\((.*?)\),\s*"(\w*)"(?:, (\d+))?,', block, re.S)]


def ios_services():
    block = re.search(r"static let services: \[ServiceItem\] = \[(.*?)\n    \]", read("ios-unique-detailing-ops/UniqueDetailingOps/Services/SeedData.swift"), re.S).group(1)
    return [(int(m[1]), json.loads(m[2]), int(m[3].replace("_", "")), float(m[4]), tuple(json.loads("[" + m[5] + "]")), IOS_ASSET[m[6]], int(m[7]) if m[7] else None)
            for m in re.finditer(r'uuidString: "5e100000-0000-0000-0000-0*(\d+)"\)!,\s*name: (".*?"),\s*price: ([\d_]+),\s*hours: ([\d.]+),\s*steps: \[(.*?)\],\s*assetName: "(\w*)"(?:,\s*repeatMonths: (\d+))?', block, re.S)]


def sections(path, pattern):
    return [tuple(m) for m in re.findall(pattern, read(path))]


def main():
    ok = True
    web, android, ios = web_services(), android_services(), ios_services()
    if not web or web != android or web != ios:
        ok = False
        print(f"PRICE LIST MISMATCH: web {len(web)}, android {len(android)}, ios {len(ios)}")
        for a, b, c in zip(web, android, ios):
            if not (a == b == c):
                print("  web    ", a, "\n  android", b, "\n  ios    ", c)
    else:
        print(f"price list: {len(web)} services identical on iOS, Android and web")

    title = r'L10n\.t\("([^"]+)", "([^"]+)", "([^"]+)"\)'
    ios_sec = sections("ios-unique-detailing-ops/UniqueDetailingOps/Models/StudioSection.swift", r'id: "\w+",\s*title: ' + title + r',\s*subtitle: ' + title)
    web_sec = sections("web-unique-detailing-ops/src/screens/Studio.tsx", r'\{ id: "\w+", title: ' + title + r', detail: ' + title)
    and_sec = sections("android-unique-detailing-ops/app/src/main/java/com/rork/uniquedetailingopsandroid/ui/screens/StudioScreen.kt", r'StudioSection\(StudioRoute\.\w+, ' + title + r', ' + title)
    if not ios_sec or ios_sec != web_sec or ios_sec != and_sec:
        ok = False
        print(f"STUDIO SECTIONS MISMATCH: ios {len(ios_sec)}, web {len(web_sec)}, android {len(and_sec)}")
        for i, (a, b, c) in enumerate(zip(ios_sec, web_sec, and_sec)):
            if not (a == b == c):
                print(f"  #{i + 1}\n  ios    ", a[:2], "\n  web    ", b[:2], "\n  android", c[:2])
    else:
        print(f"studio sections: {len(ios_sec)} identical (order, titles, subtitles, 3 languages)")
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main())
