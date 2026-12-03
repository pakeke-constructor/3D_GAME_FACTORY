-- Client Lua state (main thread). Never loads systems/server/. The server always runs in its own thread (engine/server/boot.lua).
require("engine.shared.g")
local buffer = require("string.buffer")

---@class client
client = {}

local nextId = -1000

-- Spawns a client-only ent (negative id: fx, popups, local visuals) and fires init. Returns the id.
function client.spawn(typeName, fields)
  local e = g._add(nextId, typeName, fields)
  nextId = nextId - 1
  g.call("init", e)
  return e.id
end

-- Idempotent, deferred. Only for client-only (negative-id) ents; replicas are removed by the server.
function client.kill(id)
  assert(id < 0, "client.kill on a server ent")
  return g._kill(id)
end

-- Launch args: command-line `--key=value` / `--flag` (true), overridden by the client.restart args.
client.args = arg.restart and buffer.decode(arg.restart) or {}
for _, a in ipairs(arg) do
  local k, v = a:match("^%-%-([^=]+)=?(.*)$")
  if k and client.args[k] == nil then client.args[k] = v == "" or tonumber(v) or v end
end

local cookie, server
-- Starts a fresh game instance: every Lua state is rebuilt. `args` (POD) override the command line in the next
-- client.args; `false` clears a flag (e.g. {join = false}). The ONLY way to start a new game, so module-level state
-- never leaks across playthroughs.
function client.restart(args)
  cookie = buffer.encode(args or {})
  lovr.event.restart()
end

local quit = lovr.thread.newChannel() -- per instance, so a stale quit can't reach the next game's server
function lovr.quit()
  g.call("quit")
  if server then quit:push(true); server:wait() end
end

function lovr.restart()
  lovr.quit()
  return cookie
end

require("engine.shared.loc")
require("events")
-- engine client modules (one per domain, each attaches to `client`/`g`):
require("engine.client.text")
require("engine.client.assets")
require("engine.client.pods")
require("engine.client.draw")
require("materials")
require("engine.client.net")

g.requireFolder("content")
g.requireFolder("systems/shared")
g.requireFolder("systems/client")
loc.lock() -- strings registered after this error, so the dump is complete
if client.args["loc-dump"] then loc.writeDump(); os.exit(0) end

client.connect(client.args)
if not client.args.join then -- joining a remote server: no local one
  server = lovr.thread.newThread("engine/server/boot.lua")
  server:start(client.args, quit)
end
if client.args.sandbox or client.args.live then require("sandbox") end
