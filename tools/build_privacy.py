"""Builds the public privacy-policy page (web-unique-detailing-ops/public/privacy.html)
from docs/PRIVACY_POLICY.md and tools/company.json. Run after editing either:
    python3 tools/build_privacy.py
Served at https://<web app>/privacy.html — the URL for App Store / Google Play."""
import json, pathlib, re, markdown

root = pathlib.Path(__file__).resolve().parent.parent
company = json.loads((root / "tools/company.json").read_text(encoding="utf-8"))
text = (root / "docs/PRIVACY_POLICY.md").read_text(encoding="utf-8")
text = re.sub(r"^> .*\n", "", text, flags=re.M)           # drafting notes
text = text.replace("[UAB „…“], įmonės kodas […], adresas […]",
                    f"{company['legal_name']}, įmonės kodas {company['company_code']}, adresas {company['address']}")
text = text.replace('[UAB "…"], company code […], address […]',
                    f"{company['legal_name']}, company code {company['company_code']}, address {company['address']}")
body = markdown.markdown(text)
page = f"""<!DOCTYPE html>
<html lang="lt"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Privatumo politika · Privacy Policy — Unique Motorworks</title>
<style>
 body{{margin:0;background:#0a0a0b;color:#e8e8ea;font:16px/1.6 -apple-system,BlinkMacSystemFont,"Segoe UI",Inter,sans-serif}}
 main{{max-width:760px;margin:0 auto;padding:48px 22px 80px}}
 h1{{font-size:26px;line-height:1.25;margin:0 0 8px}} h2{{font-size:20px;margin:40px 0 8px;color:#fff}}
 hr{{border:0;border-top:1px solid #2a2a2e;margin:36px 0}} strong{{color:#fff}} a{{color:#ff3355}}
 p{{margin:0 0 14px;color:#c9c9ce}} .brand{{color:#ff3355;font-weight:700;letter-spacing:.04em;font-size:13px;text-transform:uppercase}}
</style></head>
<body><main><div class="brand">Unique Motorworks</div>
{body}
<hr><p>Atnaujinta / Updated: 2026-12-08</p></main></body></html>
"""
(root / "web-unique-detailing-ops/public/privacy.html").write_text(page, encoding="utf-8")
print("written web-unique-detailing-ops/public/privacy.html")
