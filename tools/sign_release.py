"""Make and sign the list of files of a CSN release: release.json and release.sig.

    python tools/sign_release.py --new-key PATH     make a signing key (once; keep it off GitHub)
    python tools/sign_release.py PATH VERSION SERIAL  sign what is in this folder as VERSION

The private key never belongs in this repository. Ed25519 after RFC 8032, section 6.
"""
import hashlib, json, os, pathlib, sys

P = 2**255 - 19
L = 2**252 + 27742317777372353535851937790883648493
D = -121665 * pow(121666, P - 2, P) % P

def add(a, b):
    A, B = (a[1] - a[0]) * (b[1] - b[0]) % P, (a[1] + a[0]) * (b[1] + b[0]) % P
    C, E = 2 * a[3] * b[3] * D % P, 2 * a[2] * b[2] % P
    e, f, g, h = B - A, E - C, E + C, B + A
    return e * f % P, g * h % P, f * g % P, e * h % P

def times(s, p):
    q = (0, 1, 1, 0)
    while s:
        if s & 1: q = add(q, p)
        p = add(p, p); s >>= 1
    return q

GY = 4 * pow(5, P - 2, P) % P
def recover(y):
    x2 = (y * y - 1) * pow(D * y * y + 1, P - 2, P) % P
    x = pow(x2, (P + 3) // 8, P)
    if (x * x - x2) % P: x = x * pow(2, (P - 1) // 4, P) % P
    return P - x if x & 1 else x
GX = recover(GY)
G = (GX, GY, 1, GX * GY % P)

def encode(p):
    z = pow(p[2], P - 2, P); x, y = p[0] * z % P, p[1] * z % P
    return (y | (x & 1) << 255).to_bytes(32, "little")

def expand(secret):
    h = hashlib.sha512(secret).digest()
    return (int.from_bytes(h[:32], "little") & ((1 << 254) - 8)) | 1 << 254, h[32:]

def public(secret): return encode(times(expand(secret)[0], G))

def sign(secret, text):
    a, prefix = expand(secret); A = encode(times(a, G))
    r = int.from_bytes(hashlib.sha512(prefix + text).digest(), "little") % L
    R = encode(times(r, G))
    h = int.from_bytes(hashlib.sha512(R + A + text).digest(), "little") % L
    return R + ((r + h * a) % L).to_bytes(32, "little")

COMMON = ["csn-update.lua", "csn/boot.lua", "csn/util.lua", "csn/crypt.lua", "csn/sign.lua", "csn/update.lua"]
SCREEN = ["csn/ui.lua", "csn/client.lua", "csn/wizard.lua", "csn/kinds.lua", "csn/recipes.lua", "csn/stats.lua"]
PARTS = {
    "recipes": ["csn.lua", "csn/recipes.lua"],
    "controller": ["csn.lua", "csn-controller.lua", *SCREEN, "csn/secui.lua", "csn/store.lua", "csn/plan.lua", "csn/jobs.lua", "csn/bench.lua",
        "csn/terminals.lua", "csn/links.lua", "csn/possession.lua", "csn/nets.lua", "csn/power.lua", "csn/discover.lua", "csn/accounts.lua", "csn/guard.lua", "csn/audit.lua", "csn/watch.lua", "csn/backup.lua"],
    "pocket": ["csn-pocket.lua", "csn/client.lua"],
    "terminal": ["csn-terminal.lua", "csn/client.lua"],
    "backup": ["csn-backup.lua", "csn/client.lua"],
    "turtle": ["csn-turtle.lua", "csn/client.lua"],
    "machine": ["csn-machine.lua", *SCREEN],
    "diagnostic": ["csn-diag.lua"],
}

def manifest(root, version, serial):
    def entry(p):
        # Exactly the bytes Git stores and GitHub serves.
        b = (root / p).read_bytes()
        if p.endswith(".lua"): b = b.replace(b"\r\n", b"\n")
        return [len(b), hashlib.sha256(b).hexdigest()]
    parts = {k: sorted(set(v + COMMON)) for k, v in PARTS.items()}
    files = {f: entry("computer/" + f) for f in sorted({f for v in parts.values() for f in v})}
    pack = root / "packs/warzone"
    packs = {"warzone": {"list": entry("packs/warzone/pack.json"),
        "files": {f.name: entry("packs/warzone/recipes/" + f.name)[1] for f in sorted((pack / "recipes").iterdir())}}}
    return json.dumps({"format": 1, "name": "CSN", "version": version, "serial": serial, "ref": "v" + version,
        "parts": parts, "files": files, "packs": packs}, sort_keys=True, separators=(",", ":")).encode()

PREFIX = b"CSN release 1\n"
if __name__ == "__main__":
    if sys.argv[1] == "--new-key":
        path = pathlib.Path(sys.argv[2])
        if path.exists(): sys.exit("There is a key already: " + str(path))
        path.parent.mkdir(parents=True, exist_ok=True)
        secret = os.urandom(32)
        with open(os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600), "w") as f: f.write(secret.hex())
        print("public key:", public(secret).hex())
    else:
        secret = bytes.fromhex(pathlib.Path(sys.argv[1]).read_text().strip())
        root = pathlib.Path(__file__).resolve().parent.parent
        body = manifest(root, sys.argv[2], int(sys.argv[3]))
        (root / "release.json").write_bytes(body)
        (root / "release.sig").write_bytes(sign(secret, PREFIX + body).hex().encode())
        print("signed", sys.argv[2], len(body), "bytes with", public(secret).hex())
