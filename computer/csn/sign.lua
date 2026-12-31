-- Checking the signature of a CSN release. Ed25519 (RFC 8032) with SHA-512 (FIPS 180-4), written
-- after TweetNaCl by Bernstein, van Gastel, Janssen, Lange, Schwabe and Smetsers (public domain)
-- and tested against the examples in RFC 8032. Only checks; it never handles a secret, so it does
-- not matter how long it takes.
local M = {}
local band, bxor, bnot, bor, lshift, rshift = bit32.band, bit32.bxor, bit32.bnot, bit32.bor, bit32.lshift, bit32.rshift
local floor, pack, unpack = math.floor, string.pack, string.unpack

local K = {
  0x428a2f98, 0xd728ae22, 0x71374491, 0x23ef65cd, 0xb5c0fbcf, 0xec4d3b2f, 0xe9b5dba5, 0x8189dbbc,
  0x3956c25b, 0xf348b538, 0x59f111f1, 0xb605d019, 0x923f82a4, 0xaf194f9b, 0xab1c5ed5, 0xda6d8118,
  0xd807aa98, 0xa3030242, 0x12835b01, 0x45706fbe, 0x243185be, 0x4ee4b28c, 0x550c7dc3, 0xd5ffb4e2,
  0x72be5d74, 0xf27b896f, 0x80deb1fe, 0x3b1696b1, 0x9bdc06a7, 0x25c71235, 0xc19bf174, 0xcf692694,
  0xe49b69c1, 0x9ef14ad2, 0xefbe4786, 0x384f25e3, 0x0fc19dc6, 0x8b8cd5b5, 0x240ca1cc, 0x77ac9c65,
  0x2de92c6f, 0x592b0275, 0x4a7484aa, 0x6ea6e483, 0x5cb0a9dc, 0xbd41fbd4, 0x76f988da, 0x831153b5,
  0x983e5152, 0xee66dfab, 0xa831c66d, 0x2db43210, 0xb00327c8, 0x98fb213f, 0xbf597fc7, 0xbeef0ee4,
  0xc6e00bf3, 0x3da88fc2, 0xd5a79147, 0x930aa725, 0x06ca6351, 0xe003826f, 0x14292967, 0x0a0e6e70,
  0x27b70a85, 0x46d22ffc, 0x2e1b2138, 0x5c26c926, 0x4d2c6dfc, 0x5ac42aed, 0x53380d13, 0x9d95b3df,
  0x650a7354, 0x8baf63de, 0x766a0abb, 0x3c77b2a8, 0x81c2c92e, 0x47edaee6, 0x92722c85, 0x1482353b,
  0xa2bfe8a1, 0x4cf10364, 0xa81a664b, 0xbc423001, 0xc24b8b70, 0xd0f89791, 0xc76c51a3, 0x0654be30,
  0xd192e819, 0xd6ef5218, 0xd6990624, 0x5565a910, 0xf40e3585, 0x5771202a, 0x106aa070, 0x32bbd1b8,
  0x19a4c116, 0xb8d2d0c8, 0x1e376c08, 0x5141ab53, 0x2748774c, 0xdf8eeb99, 0x34b0bcb5, 0xe19b48a8,
  0x391c0cb3, 0xc5c95a63, 0x4ed8aa4a, 0xe3418acb, 0x5b9cca4f, 0x7763e373, 0x682e6ff3, 0xd6b2b8a3,
  0x748f82ee, 0x5defb2fc, 0x78a5636f, 0x43172f60, 0x84c87814, 0xa1f0ab72, 0x8cc70208, 0x1a6439ec,
  0x90befffa, 0x23631e28, 0xa4506ceb, 0xde82bde9, 0xbef9a3f7, 0xb2c67915, 0xc67178f2, 0xe372532b,
  0xca273ece, 0xea26619c, 0xd186b8c7, 0x21c0c207, 0xeada7dd6, 0xcde0eb1e, 0xf57d4f7f, 0xee6ed178,
  0x06f067aa, 0x72176fba, 0x0a637dc5, 0xa2c898a6, 0x113f9804, 0xbef90dae, 0x1b710b35, 0x131c471b,
  0x28db77f5, 0x23047d84, 0x32caab7b, 0x40c72493, 0x3c9ebe0a, 0x15c9bebc, 0x431d67c4, 0x9c100d4c,
  0x4cc5d4be, 0xcb3e42b6, 0x597f299c, 0xfc657e2a, 0x5fcb6fab, 0x3ad6faec, 0x6c44198c, 0x4a475817 }
local H = {
  0x6a09e667, 0xf3bcc908, 0xbb67ae85, 0x84caa73b, 0x3c6ef372, 0xfe94f82b, 0xa54ff53a, 0x5f1d36f1,
  0x510e527f, 0xade682d1, 0x9b05688c, 0x2b3e6c1f, 0x1f83d9ab, 0xfb41bd6b, 0x5be0cd19, 0x137e2179 }

--- SHA-512 of a string, as 64 bytes. Every 64 bit word is a pair of 32 bit halves.
function M.sha512(s)
  local len = #s
  s = s .. "\128" .. ("\0"):rep((111 - len) % 128) .. ("\0"):rep(8) .. pack(">I4I4", floor(len / 2 ^ 29), len * 8 % 2 ^ 32)
  local st = { table.unpack(H) }
  local w = {}
  for at = 1, #s, 128 do
    for i = 0, 15 do w[2 * i + 1], w[2 * i + 2] = unpack(">I4I4", s, at + 8 * i) end
    for i = 33, 159, 2 do
      local ah, al, bh, bl = w[i - 30], w[i - 29], w[i - 4], w[i - 3]
      -- s0 = rotr 1, rotr 8, shr 7; s1 = rotr 19, rotr 61, shr 6
      local s0h = bxor(bor(rshift(ah, 1), lshift(al, 31)), bor(rshift(ah, 8), lshift(al, 24)), rshift(ah, 7))
      local s0l = bxor(bor(rshift(al, 1), lshift(ah, 31)), bor(rshift(al, 8), lshift(ah, 24)), bor(rshift(al, 7), lshift(ah, 25)))
      local s1h = bxor(bor(rshift(bh, 19), lshift(bl, 13)), bor(rshift(bl, 29), lshift(bh, 3)), rshift(bh, 6))
      local s1l = bxor(bor(rshift(bl, 19), lshift(bh, 13)), bor(rshift(bh, 29), lshift(bl, 3)), bor(rshift(bl, 6), lshift(bh, 26)))
      local lo = w[i - 31] + s0l + w[i - 13] + s1l
      w[i], w[i + 1] = (w[i - 32] + s0h + w[i - 14] + s1h + floor(lo / 4294967296)) % 4294967296, lo % 4294967296
    end
    local ah, al, bh, bl, ch, cl, dh, dl, eh, el, fh, fl, gh, gl, hh, hl = table.unpack(st)
    for i = 1, 159, 2 do
      local s1h = bxor(bor(rshift(eh, 14), lshift(el, 18)), bor(rshift(eh, 18), lshift(el, 14)), bor(rshift(el, 9), lshift(eh, 23)))
      local s1l = bxor(bor(rshift(el, 14), lshift(eh, 18)), bor(rshift(el, 18), lshift(eh, 14)), bor(rshift(eh, 9), lshift(el, 23)))
      local lo = hl + s1l + bxor(band(el, fl), band(bnot(el), gl)) + K[i + 1] + w[i + 1]
      local hi = hh + s1h + bxor(band(eh, fh), band(bnot(eh), gh)) + K[i] + w[i] + floor(lo / 4294967296)
      lo = lo % 4294967296
      local s0h = bxor(bor(rshift(ah, 28), lshift(al, 4)), bor(rshift(al, 2), lshift(ah, 30)), bor(rshift(al, 7), lshift(ah, 25)))
      local s0l = bxor(bor(rshift(al, 28), lshift(ah, 4)), bor(rshift(ah, 2), lshift(al, 30)), bor(rshift(ah, 7), lshift(al, 25)))
      local l2 = lo + s0l + bxor(band(al, bl), band(al, cl), band(bl, cl))
      local h2 = hi + s0h + bxor(band(ah, bh), band(ah, ch), band(bh, ch)) + floor(l2 / 4294967296)
      hh, hl, gh, gl, fh, fl = gh, gl, fh, fl, eh, el
      local e = dl + lo
      eh, el = (dh + hi + floor(e / 4294967296)) % 4294967296, e % 4294967296
      dh, dl, ch, cl, bh, bl = ch, cl, bh, bl, ah, al
      ah, al = h2 % 4294967296, l2 % 4294967296
    end
    local new = { ah, al, bh, bl, ch, cl, dh, dl, eh, el, fh, fl, gh, gl, hh, hl }
    for i = 1, 15, 2 do
      local lo = st[i + 1] + new[i + 1]
      st[i], st[i + 1] = (st[i] + new[i] + floor(lo / 4294967296)) % 4294967296, lo % 4294967296
    end
  end
  return pack(">" .. ("I4"):rep(16), table.unpack(st))
end

-- ------------------------------------------------------------- numbers modulo 2^255 - 19
-- 16 limbs of 16 bits. A product of two needs less than 2^43, far below what a double holds exactly.
local D2 = { 61785, 9906, 39828, 60374, 45398, 33411, 5274, 224, 53552, 61171, 33010, 6542, 64743, 22239, 55772, 9222 }
local D = { 30883, 4953, 19914, 30187, 55467, 16705, 2637, 112, 59544, 30585, 16505, 36039, 65139, 11119, 27886, 20995 }
local I = { 41136, 18958, 6951, 50414, 58488, 44335, 6150, 12099, 55207, 15867, 153, 11085, 57099, 20417, 9344, 11139 }
local BX = { 54554, 36645, 11616, 51542, 42930, 38181, 51040, 26924, 56412, 64982, 57905, 49316, 21502, 52590, 14035, 8553 }
local BY = { 26200, 26214, 26214, 26214, 26214, 26214, 26214, 26214, 26214, 26214, 26214, 26214, 26214, 26214, 26214, 26214 }
local ONE, ZERO = { 1 }, { 0 }
for i = 2, 16 do ONE[i], ZERO[i] = 0, 0 end
ZERO[1] = 0

local function carry(o)
  local c = 1
  for i = 1, 16 do
    local v = o[i] + c + 65535
    c = floor(v / 65536)
    o[i] = v - c * 65536
  end
  o[1] = o[1] + c - 1 + 37 * (c - 1)
end
local function add(a, b) local o = {} for i = 1, 16 do o[i] = a[i] + b[i] end return o end
local function sub(a, b) local o = {} for i = 1, 16 do o[i] = a[i] - b[i] end return o end
local function mul(a, b)
  local t = { 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0 }
  local b1, b2, b3, b4, b5, b6, b7, b8, b9, b10, b11, b12, b13, b14, b15, b16 = table.unpack(b, 1, 16)
  for i = 1, 16 do
    local v = a[i]
    t[i] = t[i] + v * b1 t[i + 1] = t[i + 1] + v * b2 t[i + 2] = t[i + 2] + v * b3 t[i + 3] = t[i + 3] + v * b4
    t[i + 4] = t[i + 4] + v * b5 t[i + 5] = t[i + 5] + v * b6 t[i + 6] = t[i + 6] + v * b7 t[i + 7] = t[i + 7] + v * b8
    t[i + 8] = t[i + 8] + v * b9 t[i + 9] = t[i + 9] + v * b10 t[i + 10] = t[i + 10] + v * b11 t[i + 11] = t[i + 11] + v * b12
    t[i + 12] = t[i + 12] + v * b13 t[i + 13] = t[i + 13] + v * b14 t[i + 14] = t[i + 14] + v * b15 t[i + 15] = t[i + 15] + v * b16
  end
  for i = 1, 15 do t[i] = t[i] + 38 * t[i + 16] t[i + 16] = nil end
  carry(t) carry(t)
  return t
end
local function power(a, exponent) -- exponent: "p-2" = invert, "p58" = (p-5)/8
  local c = a
  if exponent == "p-2" then for i = 253, 0, -1 do c = mul(c, c) if i ~= 2 and i ~= 4 then c = mul(c, a) end end
  else for i = 250, 0, -1 do c = mul(c, c) if i ~= 1 then c = mul(c, a) end end end
  return c
end
local function bytes(n)
  local t = { table.unpack(n, 1, 16) }
  carry(t) carry(t) carry(t)
  for _ = 1, 2 do
    local m = { t[1] - 0xffed }
    for i = 2, 15 do
      m[i] = t[i] - 0xffff - (m[i - 1] < 0 and 1 or 0)
    end
    m[16] = t[16] - 0x7fff - (m[15] < 0 and 1 or 0)
    if m[16] >= 0 then for i = 1, 16 do t[i] = m[i] % 65536 end end
  end
  return pack("<" .. ("I2"):rep(16), table.unpack(t))
end
local function number(s) local n = { unpack("<" .. ("I2"):rep(16), s) } n[17] = nil n[16] = n[16] % 32768 return n end

-- ------------------------------------------------------------- the curve
local function plus(p, q)
  local a, b = mul(sub(p[2], p[1]), sub(q[2], q[1])), mul(add(p[1], p[2]), add(q[1], q[2]))
  local c, d = mul(mul(p[4], q[4]), D2), mul(p[3], q[3])
  d = add(d, d)
  local e, f, g, h = sub(b, a), sub(d, c), add(d, c), add(b, a)
  return { mul(e, f), mul(h, g), mul(g, f), mul(e, h) }
end
local function encode(p)
  local z = power(p[3], "p-2")
  local x, y = bytes(mul(p[1], z)), bytes(mul(p[2], z))
  return y:sub(1, 31) .. string.char(y:byte(32) + x:byte(1) % 2 * 128)
end
-- The negative of an encoded point, or nil when there is no such point.
local function negative(s)
  local y = number(s)
  if bytes(y) ~= s:sub(1, 31) .. string.char(s:byte(32) % 128) then return nil end -- not the shortest form
  local y2 = mul(y, y)
  local num, den = sub(y2, ONE), add(mul(y2, D), ONE)
  local d2 = mul(den, den)
  local d4 = mul(d2, d2)
  local x = mul(mul(mul(power(mul(mul(mul(d4, d2), num), den), "p58"), num), den), mul(den, den))
  if bytes(mul(mul(x, x), den)) ~= bytes(num) then x = mul(x, I) end
  if bytes(mul(mul(x, x), den)) ~= bytes(num) then return nil end
  if bytes(x):byte(1) % 2 == floor(s:byte(32) / 128) then x = sub(ZERO, x) end
  return { x, y, ONE, mul(x, y) }
end

-- ------------------------------------------------------------- whole numbers modulo the group order
local L = { 237, 211, 245, 92, 26, 99, 18, 88, 214, 156, 247, 162, 222, 249, 222, 20, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 16 }
local function reduce(s)
  local x = { s:byte(1, 64) }
  for i = 64, 33, -1 do
    local c = 0
    for j = i - 32, i - 13 do
      x[j] = x[j] + c - 16 * x[i] * L[j - (i - 32) + 1]
      c = floor((x[j] + 128) / 256)
      x[j] = x[j] - c * 256
    end
    x[i - 12] = x[i - 12] + c
    x[i] = 0
  end
  local c, top = 0, floor(x[32] / 16)
  for j = 1, 32 do
    x[j] = x[j] + c - top * L[j]
    c = floor(x[j] / 256)
    x[j] = x[j] % 256
  end
  for j = 1, 32 do x[j] = x[j] - c * L[j] end
  local out = {}
  c = 0
  for i = 1, 32 do
    local v = x[i] + c
    out[i] = v % 256
    c = floor(v / 256)
  end
  return out
end

--- Is this the signature of text by the owner of this public key (32 bytes)? pause() is called now
--- and then, since this takes about a second.
function M.verify(public, text, signature, pause)
  if type(public) ~= "string" or #public ~= 32 or type(text) ~= "string" or type(signature) ~= "string" or #signature ~= 64 then return false end
  local s = { signature:byte(33, 64) }
  for i = 32, 1, -1 do
    -- Only the one proper form of s, or a signature could be altered and still be accepted.
    if s[i] < L[i] then break end
    if s[i] > L[i] or i == 1 then return false end
  end
  local a = negative(public)
  if not a then return false end
  local h = reduce(M.sha512(signature:sub(1, 32) .. public .. text))
  local b = { BX, BY, ONE, mul(BX, BY) }
  local both = plus(a, b)
  local p = { ZERO, ONE, ONE, ZERO }
  for i = 255, 0, -1 do
    p = plus(p, p)
    local at, bit = floor(i / 8) + 1, 2 ^ (i % 8)
    local x, y = floor(h[at] / bit) % 2 == 1, floor(s[at] / bit) % 2 == 1
    if x or y then p = plus(p, x and y and both or x and a or b) end
    if pause and i % 16 == 0 then pause() end
  end
  return encode(p) == signature:sub(1, 32)
end

return M
