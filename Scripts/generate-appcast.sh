#!/usr/bin/env bash
set -euo pipefail

python3 - "$@" <<'PY'
import argparse
import email.utils
from pathlib import Path
import sys
import xml.etree.ElementTree as ET
from xml.sax.saxutils import escape

parser = argparse.ArgumentParser(description="Generate a Sparkle 2 appcast.xml for RimeGlass.")
parser.add_argument("--pkg", required=True, help="Path to the .pkg archive")
parser.add_argument("--version", required=True, help="Marketing version (e.g. 0.1.0)")
parser.add_argument("--build", required=True, help="Build version number (e.g. 1)")
parser.add_argument("--download-url", required=True, help="HTTPS download URL for the .pkg")
parser.add_argument("--release-notes-url", default="", help="Optional HTTPS release notes URL")
parser.add_argument("--channel", choices=["stable", "beta"], default="stable", help="Update channel")
parser.add_argument("--min-system-version", default="26.0", help="Minimum macOS version")
parser.add_argument("--ed-signature", default="", help="Optional Sparkle EdDSA signature")
parser.add_argument("--output", required=True, help="Output appcast.xml path")
args = parser.parse_args()

pkg_path = Path(args.pkg)
if not pkg_path.is_file():
    print(f"Error: package file not found: {pkg_path}", file=sys.stderr)
    sys.exit(1)

content_length = pkg_path.stat().st_size
pub_date = email.utils.formatdate(usegmt=True)

channel_xml = ""
if args.channel != "stable":
    channel_xml = f"\n      <sparkle:channel>{escape(args.channel)}</sparkle:channel>"

notes_xml = ""
if args.release_notes_url.strip():
    notes_xml = f"\n      <sparkle:releaseNotesLink>{escape(args.release_notes_url.strip())}</sparkle:releaseNotesLink>"

ed_sig_attr = ""
if args.ed_signature.strip():
    ed_sig_attr = f'\n        sparkle:edSignature="{escape(args.ed_signature.strip())}"'

xml_text = f"""<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle" xmlns:dc="http://purl.org/dc/elements/1.1/">
  <channel>
    <title>RimeGlass · 璃韵 更新通道</title>
    <link>https://github.com/vvjfan/RimeGlass/releases</link>
    <description>RimeGlass macOS 26+ Liquid Glass 输入法更新推送</description>
    <language>zh-CN</language>
    <item>
      <title>RimeGlass {escape(args.version)}</title>
      <pubDate>{escape(pub_date)}</pubDate>{channel_xml}
      <sparkle:version>{escape(str(args.build))}</sparkle:version>
      <sparkle:shortVersionString>{escape(args.version)}</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>{escape(args.min_system_version)}</sparkle:minimumSystemVersion>{notes_xml}
      <enclosure
        url="{escape(args.download_url)}"
        length="{content_length}"
        type="application/octet-stream"{ed_sig_attr} />
    </item>
  </channel>
</rss>
"""

ET.fromstring(xml_text)

out_path = Path(args.output)
out_path.parent.mkdir(parents=True, exist_ok=True)
out_path.write_text(xml_text, encoding="utf-8")
print(f"Generated Sparkle 2 appcast at {out_path} (length={content_length}, channel={args.channel})")
PY
