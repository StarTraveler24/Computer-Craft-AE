-- The published examples of SHA-256, HMAC and ChaCha20, and what must never be accepted.
os = { epoch = function() return 1 end, clock = function() return 1 end }
local C = assert(load(hostRead("computer/csn/crypt.lua"), "@crypt"))()
local n = 0
local function check(ok, what) if not ok then error("not ok: " .. what, 0) end n = n + 1 hostPrint("ok   " .. what) end
local h = C.hex
check(h(C.sha256("")) == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855" and
  h(C.sha256("abc")) == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad" and
  h(C.sha256("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq")) == "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1" and
  h(C.sha256(("a"):rep(1000))) == "41edece42d63e8d9bf515a9ba6932e1c20cbc9f5a5d134645adb5db1b9737ea3", "SHA-256 (FIPS 180-4 examples)")
check(h(C.hmac("Jefe", "what do ya want for nothing?")) == "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843" and
  h(C.hmac(("\170"):rep(131), "Test Using Larger Than Block-Size Key - Hash Key First")) == "60e431591ee0b67f0d8a26aacbf5b77f8e0bc6213728c5140546040f0ee37f54", "HMAC-SHA-256 (RFC 4231 examples)")
local key = "" for i = 0, 31 do key = key .. string.char(i) end
local text = "Ladies and Gentlemen of the class of '99: If I could offer you only one tip for the future, sunscreen would be it."
local sealed = C.chacha20(key, C.bytes("000000000000004a00000000"), text, 1)
check(h(sealed) == "6e2e359a2568f98041ba0728dd0d6981e97e7aec1d4360c20a27afccfd9fae0bf91b65c5524733ab8f593dabcd62b3571639d624e65152ab8f530c359f0861d807ca0dbf500d6a6156a38e088a22b65e52bc514d16ccf806818ce91ab77937365af90bbf74a35be6b40b8eedf2785e42874d", "ChaCha20 (RFC 8439 example)")
check(C.chacha20(key, C.bytes("000000000000004a00000000"), sealed, 1) == text, "and back again")
local a, b = C.session(key, "x", "y"), C.session(key, "x", "y")
local m1, m2 = C.seal(a.up, "one"), C.seal(a.up, "two")
check(C.open(b.up, m1) == "one" and C.open(b.up, m2) == "two", "a sealed message can be opened")
check(not C.open(b.up, m1) and not C.open(b.up, m2), "but only once, and never an older one")
local m3 = C.seal(a.up, "three")
check(not C.open(b.down, m3), "never as if it came from the other side")
for _, f in ipairs({ "s", "b", "m" }) do
  local bad = { t = "d", s = m3.s, b = m3.b, m = m3.m }
  if f == "s" then bad.s = bad.s + 1 else bad[f] = string.char((bad[f]:byte() + 1) % 256) .. bad[f]:sub(2) end
  check(not C.open(b.up, bad), "nor with " .. f .. " changed")
end
for _, bad in ipairs({ {}, { s = 1 }, { s = "9", b = "x", m = "y" }, { s = 0 / 0, b = "x", m = "y" }, { s = 9, b = {}, m = {} }, { s = 1e300, b = "", m = "" }, { s = 9.5, b = "", m = "" } }) do
  check(not C.open(b.up, bad), "nonsense is refused")
end
check(C.open(b.up, m3) == "three", "and none of that disturbs the real one")
check(not C.open(C.session(key, "x", "z").up, C.seal(a.up, "x")), "a message from another connection is worthless")
local c = C.code()
check(#c == 20 and C.readCode(c:lower():gsub("(%w%w%w%w%w)", "%1-")) == c and not C.readCode(c:sub(2)) and C.code() ~= c, "pairing codes survive typing")
check(#C.random(100) == 100 and C.random(16) ~= C.random(16), "random bytes differ")

-- Passwords and signatures.
check(h(C.stretch("password", "salt", 1)) == "120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b" and
  h(C.stretch("passwordPASSWORDpassword", "saltSALTsaltSALTsaltSALTsaltSALTsalt", 4096)) == "348c89dbcbd32b2f32d814b8116e84cf2b17347ebc1800181c4e2a1fb8dd53e1", "PBKDF2-HMAC-SHA-256 (RFC 7914 and RFC 6070 inputs, compared with OpenSSL)")
local S = assert(load(hostRead("computer/csn/sign.lua"), "@sign"))()
check(h(S.sha512("abc")) == "ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f" and h(S.sha512(("a"):rep(300))) == "a6a77010dd9696c23831e6549de51724df332c2075039b75fcfe6c2e6de42fbd3c80ed4073267e00c8c320712c3cdd9d65a96f90a3fe4a58a6b70a103be08e83", "SHA-512 (FIPS 180-4 example)")
local pub = C.bytes("d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a")
local rfc = C.bytes("e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e065224901555fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b")
check(S.verify(pub, "", rfc), "Ed25519 (RFC 8032, 7.1, test 1)")
check(not S.verify(pub, "x", rfc), "a signature does not fit another text")
local set = hostRead("tests/releases.json")
local text = "CSN release 1\n" .. set:match('"one": {%s*"json": "(.-)",%s*"sig"'):gsub('\\"', '"')
local good = C.bytes(set:match('"one".-"sig": "(%x+)"'))
check(S.verify(pub, text, good), "a signed release list is accepted")
local taken = 0
for i = 1, 64, 3 do
  local bad = good:sub(1, i - 1) .. string.char(bit32.bxor(good:byte(i), 1)) .. good:sub(i + 1)
  if S.verify(pub, text, bad) then taken = taken + 1 end
end
for _, i in ipairs({ 1, 20, #text }) do if S.verify(pub, text:sub(1, i - 1) .. "#" .. text:sub(i + 1), good) then taken = taken + 1 end end
for _, bad in ipairs({ "", good:sub(1, 63), good .. "x", ("\0"):rep(64), C.bytes("4a0adda21be606407064e0e32ca4a6a66bc007cf2b5e729bb08b8858c0019e5c87de25a8d03fdbc64cb1dab02e0ad059b0675d897f57c843e589b5c0abe3e314"), pub .. good:sub(33) }) do
  local ok, yes = pcall(S.verify, pub, text, bad)
  if ok and yes then taken = taken + 1 end
end
if S.verify(("\1"):rep(32), text, good) then taken = taken + 1 end
check(taken == 0, "changed, cut, empty and non-canonical signatures, other texts and keys are refused")
hostPrint(n .. " checks passed")
