---
name: lovr
description: "LOVR 0.19 gotchas: math (vector/quaternion), shaders, physics, missing APIs. Read before writing LOVR code."
---
# LOVR 0.19 primer (LuaJIT)
Gaps in your LOVR knowledge. For anything else, check `lovr_docs(...)` instead of guessing.

## Math changed in 0.19
- Deprecated: vec2/vec3/vec4/quat/mat4 temporaries, lovr.math.newVec2/newVec3/newVec4/newQuat, drain, t.math.globals.
- Use globals vector(x, y, z) and quaternion(angle, ax, ay, az) / quaternion.pack(x, y, z, w).
  Immutable tables; operators work (v * 2, a + b, q * v, q1 * q2). Constants: vector.up, vector.forward (0, 0, -1), quaternion.identity.
- Functions accept numbers, vectors or plain tables {x, y, z} for positions/rotations.
- Matrices: lovr.math.newMat4() (mutable).
- Y up, -Z forward, meters, radians. Numeric rotations are angle-axis: (angle, ax, ay, az).

## Shaders (GLSL on Vulkan)
- Entry is `vec4 lovrmain()`. Vertex returns DefaultPosition; fragment returns DefaultColor
  (= Color * getPixel(ColorTexture, UV)).
- Built-ins: PositionWorld, Normal, UV, Color, CameraPositionWorld, Resolution, ClipFromLocal.
- `uniform vec4 tint;` set via pass:send('tint', {1, 0, 0, 1}).
- Errors only appear at runtime when the shader is created: run the game after shader edits.
- Depth is reverse-Z with an infinite far plane (default depth test 'gequal').

## Physics (Jolt)
- lovr.physics.newWorld({ tags = { 'player', 'wall' } }); world:setGravity(0, -9.8, 0); world:update(dt).
- Collision events: world:setCallbacks({ filter, enter, exit, contact }). world:collide/computeOverlaps are gone.
- Queries: world:raycast, querySphere, queryBox, shapecast, overlapShape.

## Other
- Desktop game: t.modules.headset = false in conf.lua (otherwise the VR simulator drives the camera).
- Networking: local enet = require 'enet' (lua-enet: enet.host_create, host:service(ms), peer:send(data, ch, 'reliable')).
- Background work: lovr.task.start(function() ... end) (coroutine tasks), not raw threads.
- Mouse capture: lovr.system.setMouseMode('relative').
- Audio is always Steam Audio. Occlusion geometry: lovr.audio.newAudioMesh.

## Do NOT exist
lovr.filesystem.getInfo (use isFile/isDirectory/getSize/getLastModified), lovr.headset.getBoundsGeometry, lovr.audio.setGeometry.
