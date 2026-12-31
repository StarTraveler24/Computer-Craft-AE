-- Messages between the controller and its workers. Wired modems only: anyone who can
-- reach the cable can already reach the chests, so no password is needed here.
local N = {}
N.__index = N
N.CHANNEL = 4717

function N.new(modem, me, side)
  modem.open(N.CHANNEL)
  return setmetatable({ modem = modem, me = me, side = side, replies = {}, waiting = {}, nextId = os.epoch("utc") }, N)
end

function N:send(to, msg)
  msg.csn, msg.from, msg.to = 1, self.me, to
  self.modem.transmit(N.CHANNEL, N.CHANNEL, msg)
end

--- Ask a worker something and wait for the answer. nil means no answer (perhaps unloaded).
function N:ask(to, msg, timeout)
  self.nextId = self.nextId + 1
  local id = self.nextId
  msg.ask = id
  self.waiting[id] = true
  self:send(to, msg)
  local timer = os.startTimer(timeout or 3)
  while self.replies[id] == nil do
    local event, value = os.pullEvent()
    if event == "timer" and value == timer then break end
  end
  os.cancelTimer(timer)
  local reply = self.replies[id]
  self.replies[id], self.waiting[id] = nil, nil
  return reply
end

--- Answer a message that came from ask().
function N:reply(msg, answer)
  answer.answer = msg.ask
  self:send(msg.from, answer)
end

--- Receive forever, handing every message that is not an answer to handler(msg).
function N:listen(handler)
  while true do
    local _, side, channel, _, msg = os.pullEvent("modem_message")
    -- Radio is not the cable: nothing sent through the air is a message from a worker.
    if channel == N.CHANNEL and (not self.side or side == self.side) and type(msg) == "table" and msg.csn == 1
      and (msg.to == self.me or msg.to == "all") and msg.from ~= self.me then
      if msg.answer then
        if self.waiting[msg.answer] then
          self.replies[msg.answer] = msg
          os.queueEvent("csn_reply")
        end
      else
        handler(msg)
      end
    end
  end
end

return N
