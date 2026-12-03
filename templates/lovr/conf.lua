function lovr.conf(t)
  t.identity = "game"
  t.modules.headset = false
  t.window.title = "game"
  t.window.width, t.window.height = 1280, 720
  t.window.resizable = true
  for _, a in ipairs(arg) do
    if a == "--headless" or a == "--loc-dump" then t.window = nil end
  end
end
