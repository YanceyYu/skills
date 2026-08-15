#!/usr/bin/env python3
"""
encode_for_obsidian.py — Read a text file, JSON-encode its content, write the
encoded string to a JS snippet file that can be passed to `obsidian eval`.

Usage: encode_for_obsidian.py <input_txt> <output_js>

Generates a JS file containing: JSON.parse("<encoded>")
where <encoded> is a single-line JSON-escaped version of the original content.
"""
import json, sys

in_path = sys.argv[1]
out_path = sys.argv[2]

with open(in_path, 'r', encoding='utf-8') as f:
    content = f.read()

# json.dumps produces a single-line string with proper \n \u \t escaping.
# Wrap in JSON.parse('...') so the JS engine decodes back to original.
encoded = json.dumps(content, ensure_ascii=False)

with open(out_path, 'w', encoding='utf-8') as f:
    f.write("JSON.parse(" + json.dumps(encoded, ensure_ascii=False) + ")\n")

print("[OK] wrote", out_path, "(" + str(len(content)) + " chars ->", str(len(encoded)), "encoded)")