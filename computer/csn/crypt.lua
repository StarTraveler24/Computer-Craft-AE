-- Secret messages over open radio, in plain Lua. Nothing invented here: SHA-256 (FIPS 180-4),
-- HMAC (RFC 2104) and ChaCha20 (RFC 8439), checked in the tests against the published examples.
local C = {}
local band, bxor, bnot, rrotate, lrotate, rshift = bit32.band, bit32.bxor, bit32.bnot, bit32.rrotate, bit32.lrotate, bit32.rshift
local char, byte, pack, unpack = string.char, string.byte, string.pack, string.unpack

-- The published constants.
local K = {
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
  0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
  0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
  0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
  0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
  0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2 }

local IV = { 0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19 }
local w = {}
-- Work through whole blocks of s, starting from the eight numbers in h. Returns the new eight.
local function run(h, s)
  local h1, h2, h3, h4, h5, h6, h7, h8 = h[1], h[2], h[3], h[4], h[5], h[6], h[7], h[8]
  for at = 1, #s, 64 do
    w[1], w[2], w[3], w[4], w[5], w[6], w[7], w[8], w[9], w[10], w[11], w[12], w[13], w[14], w[15], w[16] = unpack(">I4I4I4I4I4I4I4I4I4I4I4I4I4I4I4I4", s, at)
    for i = 17, 64 do
      local a, b = w[i - 15], w[i - 2]
      w[i] = (w[i - 16] + bxor(rrotate(a, 7), rrotate(a, 18), rshift(a, 3)) + w[i - 7] + bxor(rrotate(b, 17), rrotate(b, 19), rshift(b, 10))) % 4294967296
    end
    local a, b, c, d, e, f, g, h = h1, h2, h3, h4, h5, h6, h7, h8
    for i = 1, 64 do
      local t1 = h + bxor(rrotate(e, 6), rrotate(e, 11), rrotate(e, 25)) + bxor(band(e, f), band(bnot(e), g)) + K[i] + w[i]
      local t2 = bxor(rrotate(a, 2), rrotate(a, 13), rrotate(a, 22)) + bxor(band(a, b), band(a, c), band(b, c))
      h, g, f, e, d, c, b, a = g, f, e, (d + t1) % 4294967296, c, b, a, (t1 + t2) % 4294967296
    end
    h1, h2, h3, h4 = (h1 + a) % 4294967296, (h2 + b) % 4294967296, (h3 + c) % 4294967296, (h4 + d) % 4294967296
    h5, h6, h7, h8 = (h5 + e) % 4294967296, (h6 + f) % 4294967296, (h7 + g) % 4294967296, (h8 + h) % 4294967296
  end
  return { h1, h2, h3, h4, h5, h6, h7, h8 }
end
local function bytesOf(h) return pack(">I4I4I4I4I4I4I4I4", h[1], h[2], h[3], h[4], h[5], h[6], h[7], h[8]) end

--- SHA-256 of a string, as 32 bytes.
function C.sha256(s)
  local len = #s
  return bytesOf(run(IV, s .. "\128" .. ("\0"):rep((55 - len) % 64) .. pack(">I4I4", math.floor(len / 2 ^ 29), len * 8 % 2 ^ 32)))
end

local function pad(key, x)
  local out = {}
  for i = 1, 64 do out[i] = char(bxor(byte(key, i) or 0, x)) end
  return table.concat(out)
end
function C.hmac(key, text)
  if #key > 64 then key = C.sha256(key) end
  return C.sha256(pad(key, 0x5c) .. C.sha256(pad(key, 0x36) .. text))
end

--- PBKDF2 with HMAC-SHA-256 (RFC 8018), 32 bytes: slow on purpose, so that stolen password hashes
--- are expensive to try out. pause() is called every so many rounds.
function C.stretch(password, salt, rounds, pause)
  if #password > 64 then password = C.sha256(password) end
  local inner, outer = run(IV, pad(password, 0x36)), run(IV, pad(password, 0x5c))
  local tail = "\128" .. ("\0"):rep(23) .. pack(">I8", 768) -- 64 + 32 bytes in all
  local u = C.hmac(password, salt .. "\0\0\0\1")
  local t = { unpack(">I4I4I4I4I4I4I4I4", u) }
  for i = 2, rounds do
    local h = run(outer, bytesOf(run(inner, u .. tail)) .. tail)
    u = bytesOf(h)
    for j = 1, 8 do t[j] = bxor(t[j], h[j]) end
    if pause and i % 400 == 0 then pause() end
  end
  return bytesOf(t)
end

--- Encrypt or decrypt (the same thing) with a 32 byte key and a 12 byte nonce.
function C.chacha20(key, nonce, text, counter)
  local k1, k2, k3, k4, k5, k6, k7, k8 = unpack("<I4I4I4I4I4I4I4I4", key)
  local n1, n2, n3 = unpack("<I4I4I4", nonce)
  local out = {}
  counter = counter or 0
  for at = 1, #text, 64 do
    local s = { 0x61707865, 0x3320646e, 0x79622d32, 0x6b206574, k1, k2, k3, k4, k5, k6, k7, k8, counter, n1, n2, n3 }
    local x = {}
    for i = 1, 16 do x[i] = s[i] end
    local function quarter(a, b, c, d)
      local xa, xb, xc, xd = x[a], x[b], x[c], x[d]
      xa = (xa + xb) % 4294967296 xd = lrotate(bxor(xd, xa), 16)
      xc = (xc + xd) % 4294967296 xb = lrotate(bxor(xb, xc), 12)
      xa = (xa + xb) % 4294967296 xd = lrotate(bxor(xd, xa), 8)
      xc = (xc + xd) % 4294967296 xb = lrotate(bxor(xb, xc), 7)
      x[a], x[b], x[c], x[d] = xa, xb, xc, xd
    end
    for _ = 1, 10 do
      quarter(1, 5, 9, 13) quarter(2, 6, 10, 14) quarter(3, 7, 11, 15) quarter(4, 8, 12, 16)
      quarter(1, 6, 11, 16) quarter(2, 7, 12, 13) quarter(3, 8, 9, 14) quarter(4, 5, 10, 15)
    end
    for i = 1, 16 do x[i] = (x[i] + s[i]) % 4294967296 end
    local stream = pack("<I4I4I4I4I4I4I4I4I4I4I4I4I4I4I4I4", table.unpack(x))
    local piece = text:sub(at, at + 63)
    local bytes, keys = { byte(piece, 1, -1) }, { byte(stream, 1, #piece) }
    for i = 1, #bytes do bytes[i] = bxor(bytes[i], keys[i]) end
    out[#out + 1] = char(table.unpack(bytes))
    counter = counter + 1
  end
  return table.concat(out)
end

--- Same text? Takes equally long wherever they differ.
function C.equal(a, b)
  if type(a) ~= "string" or type(b) ~= "string" or #a ~= #b then return false end
  local d = 0
  for i = 1, #a do d = d + bxor(byte(a, i), byte(b, i)) end
  return d == 0
end

function C.hex(s) return (s:gsub(".", function(c) return ("%02x"):format(byte(c)) end)) end
function C.bytes(h) return (h:gsub("%x%x", function(x) return char(tonumber(x, 16)) end)) end

-- ------------------------------------------------------------- chance
-- ComputerCraft has no source of secrets. Everything hard to guess goes in here: its own random
-- numbers, memory addresses, and above all the exact moments people press things.
local pool = ""
function C.stir(...)
  local parts = { pool, tostring({}), tostring(os.epoch("utc")), tostring(os.clock()) }
  for i = 1, select("#", ...) do parts[#parts + 1] = tostring((select(i, ...))) end
  for _ = 1, 4 do parts[#parts + 1] = tostring(math.random()) end
  pool = C.sha256(table.concat(parts, "|"))
end
--- Collect chance once at the start: how far the computer counts between two ticks of the clock
--- differs every time, and a seed kept from the last run makes a cold start no weaker than a warm one.
function C.gather(path)
  local f = path and fs.exists(path) and fs.open(path, "rb")
  if f then C.stir(f.readAll()) f.close() end
  local count, last, seen = 0, os.epoch("utc"), {}
  for _ = 1, f and 60000 or 400000 do
    count = count + 1
    local t = os.epoch("utc")
    if t ~= last then seen[#seen + 1], last, count = count, t, 0 end
  end
  C.stir(count, table.concat(seen, ","))
  if path then
    pcall(function()
      local o = fs.open(path, "wb")
      o.write(C.hmac(C.random(32), "seed")) o.close()
    end)
  end
end
function C.random(n)
  local out = ""
  while #out < n do
    C.stir(n)
    out = out .. C.hmac(pool, "out")
    pool = C.hmac(pool, "next") -- what was given out cannot be worked back from what is left
  end
  return out:sub(1, n)
end

-- ------------------------------------------------------------- pairing codes and sealed messages
local LETTERS = "0123456789ABCDEFGHJKMNPQRSTVWXYZ" -- no I, L, O or U: they are misread
--- 20 letters, 100 bits: typed once, impossible to try out.
function C.code()
  local out = ""
  for c in C.random(20):gmatch(".") do local i = byte(c) % 32 + 1 out = out .. LETTERS:sub(i, i) end
  return out
end
-- The last letter of a pairing code follows from the others, so that a slip of the finger is noticed
-- before anything is sent. 95 bits are left to guess.
local function last(code) local i = byte(C.hmac(code:sub(1, 19), "csn pairing code check")) % 32 + 1 return LETTERS:sub(i, i) end
function C.pairCode() local code = C.code():sub(1, 19) return code .. last(code) end
--- false: something was mistyped, or the code is from a controller older than v1.0.0-rc2.
function C.codeFits(code) return last(code) == code:sub(20) end
--- Tidy up what somebody typed. nil when it cannot be a code.
function C.readCode(text)
  local t = text:upper():gsub("[^%w]", ""):gsub("O", "0"):gsub("[IL]", "1")
  if #t ~= 20 or t:find("[^" .. LETTERS .. "]") then return nil end
  return t
end
function C.keyOf(code) return C.hmac(code, "csn pocket key 1") end
--- Each device has a channel of its own, which only a holder of the code can know.
function C.channelOf(code) return 10000 + unpack(">I4", C.hmac(code, "csn pocket channel 1")) % 50000 end

--- Fresh keys for one connection, different for each direction. up = from the pocket computer.
function C.session(key, a, b)
  local s = C.hmac(key, "csn session 1" .. a .. b)
  local function pair(way) return { enc = C.hmac(s, way .. " enc"), mac = C.hmac(s, way .. " mac"), seq = 0 } end
  return { up = pair("up"), down = pair("down") }
end
function C.seal(k, text)
  k.seq = k.seq + 1
  local head = pack(">I8", k.seq)
  local body = C.chacha20(k.enc, "\0\0\0\0" .. head, text)
  return { t = "d", s = k.seq, b = body, m = C.hmac(k.mac, head .. body):sub(1, 16) }
end
--- The text, or nil if it is forged, changed, or has been seen before.
function C.open(k, msg)
  local s = msg.s
  if type(s) ~= "number" or not (s > k.seq and s < 2 ^ 52) or s % 1 ~= 0 or type(msg.b) ~= "string" then return nil end
  local head = pack(">I8", s)
  if not C.equal(C.hmac(k.mac, head .. msg.b):sub(1, 16), msg.m) then return nil end
  k.seq = s
  return C.chacha20(k.enc, "\0\0\0\0" .. head, msg.b)
end

return C
