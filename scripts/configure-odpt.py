#!/usr/bin/env python3
"""Store a personal ODPT challenge token outside version control. Never print it."""
import argparse
import os
from pathlib import Path
import plistlib

parser = argparse.ArgumentParser()
parser.add_argument('key_file', type=Path)
args = parser.parse_args()
key = args.key_file.expanduser().read_text().strip()
if not key or any(c.isspace() for c in key):
    parser.error('The key file must contain one access token.')
root = Path(__file__).resolve().parents[1]
output = root / '.local' / 'ODPTConfiguration.plist'
output.parent.mkdir(exist_ok=True)
with output.open('wb') as file:
    plistlib.dump({'ChallengeAccessToken': key}, file)
os.chmod(output, 0o600)
print('Local ODPT configuration updated (token hidden). Rebuild the app and widget.')
