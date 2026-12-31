#!/usr/bin/env python3
"""Filter a CSN recipe export and make small JSON pages for CC:Tweaked."""
import argparse
import hashlib
import json
from pathlib import Path

def encode(obj):
    return json.dumps(obj, ensure_ascii=True, separators=(",", ":")).encode("utf-8")

def process(source, output, filters, categories, limit, source_mode):
    data = json.loads(source.read_text(encoding="utf-8"))
    if data.get("schema_version") != 1 or data.get("complete") is not True:
        raise ValueError("Expected a completed CSN schema 1 export")
    output.mkdir(parents=True, exist_ok=False)
    pages, current = [], []
    skipped = []
    def flush():
        if not current:
            return
        body = encode(current)
        name = f"page-{len(pages)+1:05d}.json"
        (output/name).write_bytes(body)
        pages.append({"file":name,"bytes":len(body),"records":len(current),
                      "sha256":hashlib.sha256(body).hexdigest()})
        current.clear()
    total = 0
    for section in ("server_synced", "jei"):
        if source_mode != "both" and section != source_mode:
            continue
        for record in data.get(section, []):
            if not isinstance(record, dict):
                continue
            rid = record.get("id", record.get("display_key", ""))
            if filters and not any(rid.startswith(f) for f in filters):
                continue
            if categories and record.get("category", record.get("type","")) not in categories:
                continue
            single = encode([record])
            if len(single) > limit:
                skipped.append({"source":section,"id":rid,"bytes":len(single)})
                continue
            if current and len(encode(current)) + len(single) - 1 > limit:
                flush()
            current.append(record)
            total += 1
    flush()
    manifest = {"schema_version":1,"source_export":source.name,"record_count":total,
                "max_page_bytes":limit,"pages":pages,"oversized_count":len(skipped),
                "selection":{"prefix":filters,"category":categories,"source":source_mode}}
    (output/"manifest.json").write_bytes(encode(manifest))
    (output/"oversized.json").write_bytes(encode(skipped))
    return manifest

if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("source",type=Path)
    p.add_argument("output",type=Path)
    p.add_argument("--prefix",action="append",default=[],help="Recipe ID prefix, repeatable")
    p.add_argument("--category",action="append",default=[],help="Exact recipe type/category")
    p.add_argument("--source",dest="source_mode",choices=["both","server_synced","jei"],default="both")
    p.add_argument("--max-page-bytes",type=int,default=32768)
    a=p.parse_args()
    if a.max_page_bytes < 256:
        p.error("Page size must be at least 256")
    m=process(a.source,a.output,a.prefix,a.category,a.max_page_bytes,a.source_mode)
    print(f"{m['record_count']} records, {len(m['pages'])} pages, {m['oversized_count']} oversized records skipped")
