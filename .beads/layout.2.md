# net_packets: s2c(...)/c2s(...) helpers
status: closed
priority: 2
created: 2026-12-03 21:51

engine/shared/net_packets.lua: {"welcome", {"int"}, "s2c"} -> s2c("welcome", {"int"}) (and c2s). Channel arg stays optional. Files: engine/shared/net_packets.lua, engine/shared/net.lua (consumer), NET.md if it shows the format.

## Notes
- 2026-12-03 21:55: done. s2c/c2s local helpers build records; net.lua setup loop simplified. Smoke/bench/run ok.
