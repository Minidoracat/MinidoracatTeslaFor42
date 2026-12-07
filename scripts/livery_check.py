# -*- coding: utf-8 -*-
"""塗裝資料包來源雜湊與 Livery.lua L.UV 版次契約：
scripts/verify_local.py 會呼叫；單獨跑 `python scripts/livery_check.py`。

檢查：
1. scripts/livery/packs.json 的 sources sha256 與 MOD/ 現有 FBX 一致（不同則提示重跑 export_pack.py）。
2. shared/MinidoracatTesla/Livery.lua 定義 L.UV 時，每台車版次與 packs.json 一致（未定義則 SKIP）。
"""
import hashlib
import json
import os
import re
import sys

REPO = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PACKS_JSON = os.path.join(REPO, "scripts", "livery", "packs.json")
LIVERY_LUA = os.path.join(
    REPO, "MOD", "MinidoracatTeslaFor42", "Contents", "mods", "MinidoracatTeslaFor42",
    "42", "media", "lua", "shared", "MinidoracatTesla", "Livery.lua"
)
_LONG_COMMENT = re.compile(r"--\[(=*)\[.*?\]\1\]", re.S)


def main():
    if not os.path.isfile(PACKS_JSON):
        print("塗裝資料包檢查 SKIP（找不到 scripts/livery/packs.json）")
        return 0

    with open(PACKS_JSON, encoding="utf-8") as fh:
        entries = json.load(fh)

    bad = []
    for ent in entries:
        car = ent["car"]
        for rel, want_sha in ent.get("sources", {}).items():
            fpath = os.path.join(REPO, *rel.split("/"))
            if not os.path.isfile(fpath):
                bad.append(f"{car}：找不到 {rel}（車身改了，重跑 export_pack.py --car {car}）")
                continue
            h = hashlib.sha256()
            with open(fpath, "rb") as bf:
                for blk in iter(lambda: bf.read(65536), b""):
                    h.update(blk)
            if h.hexdigest() != want_sha:
                bad.append(f"{car}：{rel} 雜湊不符（車身改了，重跑 export_pack.py --car {car}）")

    uv_note = ""
    if not os.path.isfile(LIVERY_LUA):
        uv_note = "；SKIP UV 版次（找不到 shared/MinidoracatTesla/Livery.lua）"
    else:
        with open(LIVERY_LUA, encoding="utf-8", errors="replace") as fh:
            lsrc = _LONG_COMMENT.sub(" ", fh.read())
        lsrc = "\n".join(ln.split("--", 1)[0] for ln in lsrc.split("\n"))
        m_uv = re.search(r"\bL\.UV\s*=\s*\{([^}]*)\}", lsrc, re.S)
        if not m_uv:
            uv_note = "；SKIP UV 版次（Livery.lua 尚未定義 L.UV 表）"
        else:
            lua_uv = {k: int(v) for k, v in re.findall(r'\[\s*["\']([^"\']+)["\']\s*\]\s*=\s*(\d+)', m_uv.group(1))}
            for ent in entries:
                key = f"Base.{ent['vehicle']}"
                want_uv = int(ent["uv"])
                if key not in lua_uv:
                    bad.append(f"{ent['car']}：L.UV 缺少 {key}（packs.json uv={want_uv}）")
                elif lua_uv[key] != want_uv:
                    bad.append(f"{ent['car']}：L.UV[{key}]={lua_uv[key]}，packs.json uv={want_uv}")

    if bad:
        print(f"塗裝資料包來源車身與 UV 版次不符：" + "；".join(bad) + uv_note)
        return 1
    print(f"塗裝資料包來源車身與 UV 版次一致（{len(entries)} 車）" + uv_note)
    return 0


if __name__ == "__main__":
    sys.exit(main())
