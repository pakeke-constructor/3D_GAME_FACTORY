-- Client Lua state (main thread). Never loads server/. The server always runs in its own thread (engine/server/boot.lua).
require("engine.shared.g")
local pod = require("engine.shared.pod")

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

-- Launch args: the restart cookie if restarted, else command-line `--key=value` / `--flag` (true).
local function parseArgs()
  if arg.restart then return pod.decode(arg.restart) end
  local args = {}
  for _, a in ipairs(arg) do
    local k, v = a:match("^%-%-([^=]+)=?(.*)$")
    if k then args[k] = v == "" or tonumber(v) or v end
  end
  return args
end
client.args = parseArgs()

local server, cookie
-- Starts a fresh game instance: the whole Lua state is rebuilt, `args` arrives as client.args. The ONLY way to
-- start a new game, so module-level state never leaks across playthroughs.
function client.restart(args)
  cookie = pod.encode(args or {})
  lovr.event.restart()
end

local function stopServer()
  if not server then return end
  lovr.thread.getChannel("server.quit"):push(true)
  server:wait()
  server = nil
end

function lovr.restart()
  g.call("quit")
  stopServer()
  return cookie
end

function lovr.quit()
  g.call("quit")
  stopServer()
end

require("engine.shared.loc")
require("events")
-- engine client modules (one per domain, each attaches to `client`/`g`):
require("engine.client.text")
require("engine.client.assets")
require("engine.client.draw")
require("materials")

require("engine.client.net")
if not client.args.join then -- joining a remote server: no local one
  lovr.thread.getChannel("server.quit"):clear()
  require("engine.shared.net").resetLocal()
  server = lovr.thread.newThread("engine/server/boot.lua")
  server:start(client.args)
end
client.connect(client.args)

g.requireFolder("content")
g.requireFolder("shared")
g.requireFolder("client")
loc.lock() -- strings registered after this error, so the dump is complete
if client.args["loc-dump"] then loc.writeDump(); os.exit(0) end
