# ref: point at a video moment, agent recreates the effect
Status: active (spike done, shape not agreed)

## Motivation
User: "point at a youtube video, and say: i want the effect from 5:43, notice the sparks. then a small agent spins up, downloads / cuts the video, plans, and then implements."
Words are a weak spec for VFX. A video frame is a precise one, and the agent can measure from it (frame counts, particle counts, colors). The human gives taste. The agent does the tedious matching.

## Shape
The task line is the SSOT: `ref: <url> @ <time> "<note>"`. The note is the acceptance criterion.
1 ref = 1 bead = 1 agent = 1 branch, per the orchestrator rule. No new agent role: it's a content agent (or sound/model agent) with the REF protocol in its prompt.

Stages:
1. fetch: url + window -> frames. Pure function, cached in `.refs/<id>@<start>-<end>/`. This is derived state: delete it and it regenerates.
2. observe: the agent triages the contact sheet, drills down on a narrower window at higher fps, and writes a layer breakdown (shape, count, timing, motion, color and size over life, blending).
3. plan: `.plans/<effect>.md`, containing the breakdown, the key frames, and the LOVR technique per layer.
4. implement: a data-driven effect in the template's VFX system.
5. verify: render the effect at the same time offsets as the key frames, compare side by side, iterate at most 3 times.

The fetch stage is role-agnostic. The clip has audio, so a sound agent can reuse it with a different observe checklist (VFX, sound and model each get their own).

## Ideology check
- Less code: is a tool even justified? The alternative is no tool: a 3-line yt-dlp/ffmpeg recipe in the doc. The tool earns its ~60 lines only by giving deterministic paths, timestamped frame names and the contact sheet. Decide this after the first real runs.
- State: `.refs/` is a cache keyed by its inputs, so it is idempotent. Open issue: the plan references gitignored frames, so a fresh clone has dangling paths. Options: (a) commit the 2-4 key frames next to the effect, small jpgs that are useful for later regressions; (b) accept it, because the fetch command regenerates them. Leaning (a).
- Verify is the real value. Without it this is vibe-coding with pictures. It needs determinism in the template: seeded RNG and fixed dt, so `effect at t=0.25s` is reproducible and capturable. This is a template requirement, not a ref feature.

## Blockers (template)
- Screenshot or preview harness: render effect X from camera Y at offsets [t...] to png. Blocks step 5.
- VFX conventions: a particle/effect data format, deterministic. Blocks step 4.

## Spike findings
- `tools/ref.py` (spike) works: a 5s window takes ~7s. Needs a JS runtime: node via `js_runtimes`. Use `force_keyframes_at_cuts` for accurate timestamps.
- The cache key must be the window, not the target time. A bug from keying on target time handed narrower windows the old clip with wrong timestamps.
- A 4x4 contact sheet (one 1920x1440 image) is the right triage primitive, because images are expensive in context.
- Unverified: YouTube blocking VPS/datacenter IPs. It may need a cookiefile, or fetching on the laptop.
- `tools/REF.md` is a draft of the protocol text. It is premature until the blockers exist.

## Files
- tools/ref.py, tools/REF.md (spike), requirements.txt (yt-dlp[default])
- runtime/runtime.py: future dispatch of `ref:` beads
