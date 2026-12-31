"""Make tests/releases.json: small signed releases for the update tests. Signed with the published
test key of RFC 8032 (7.1, test 1), which CSN does not trust. python tests/make_releases.py"""
import hashlib, json, pathlib, sys
here = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(here.parent / "tools"))
from sign_release import PREFIX, public, sign
SECRET = bytes.fromhex("9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60")
OTHER = bytes([7]) * 32

def release(version, serial, word, secret=SECRET):
    files = {"csn-turtle.lua": '_G.ran = "%s" while true do os.pullEvent() end\n' % word, "csn/extra.lua": 'return "%s"\n' % word}
    body = json.dumps({"format": 1, "name": "CSN", "version": version, "serial": serial, "ref": "v" + version, "parts": {"turtle": sorted(files)}, "packs": {},
        "files": {f: [len(b), hashlib.sha256(b.encode()).hexdigest()] for f, b in files.items()}}, sort_keys=True, separators=(",", ":"))
    return {"json": body, "sig": sign(secret, PREFIX + body.encode()).hex(), "files": files}

out = {"key": public(SECRET).hex(), "one": release("1.0", 1, "one"), "two": release("2.0", 2, "two"), "foreign": release("3.0", 3, "evil", OTHER)}
(here / "releases.json").write_bytes(json.dumps(out, indent=1).encode())
