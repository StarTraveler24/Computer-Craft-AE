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
hostPrint(n .. " checks passed")
