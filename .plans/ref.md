# ref: point at a video moment, agent recreates the effect
Status: active (shape agreed-ish, nothing built)

## Motivation
User: "point at a youtube video, and say: i want the effect from 5:43, notice the sparks. then a small agent spins up, downloads / cuts the video, plans, and then implements."
Words are a weak spec for VFX. A video frame is a precise one, and the agent can measure from it. The human gives taste. The agents do the tedious matching.

## Shape: split the pipeline by agent
User: "split the pipeline up via agent. agents are excellent at yt-dlp and ffmpeg. have a hardcoded tool that the ref-agent has to pre-process the video into frames (spins up subagent)"

Task line, the SSOT: `ref: <url> @ <time> "<note>"`. The note is the acceptance criterion.

ref-agent: 1 bead = 1 agent = 1 branch, as usual.
- It must call the hardcoded tool `preprocess_video(url, time, note)` first. It never touches yt-dlp/ffmpeg itself.
- It gets back a few key frames plus a short text, then observes, plans (`.plans/<effect>.md`), implements, and verifies.

`preprocess_video` tool: hardcoded interface, agent-implemented work.
- Spins up a frames-subagent with a fixed prompt. The subagent uses yt-dlp/ffmpeg however it likes: it finds the real moment (human timestamps are ±2s), crops to the effect named in the note, and drills down to higher fps where it matters.
- Why a subagent: yt-dlp errors, ffmpeg logs and triage images burn context. The ref-agent only sees the distilled result.
- Hardcoded parts are the prompt, the output contract, and a validation check. The tool code checks the contract, not the subagent's process. If the contract fails, it retries once, then fails the bead.
- Idempotent: if `.refs/<key>/` already satisfies the contract, it skips the subagent. `.refs/` is derived cache.

Output contract (`.refs/<video_id>@<time>/`, sketch):
- `frames/t<sec>.jpg`: 2-6 key frames, cropped to the effect, named by video second.
- `ref.md`: the actual time range, where the effect sits in the frame, and one line per frame saying what it shows (onset, peak, decay...).
- `clip.mp4`: the cut window with audio, so the sound agent can reuse it.

The frames-subagent prompt carries the spike gotchas:
- yt-dlp needs a JS runtime: node, via `--js-runtimes node`.
- Use `--download-sections` with `--force-keyframes-at-cuts` for accurate timestamps.
- Use a contact sheet (`tile=4x4`) for cheap triage.
- Key the cache by the window.

## Ideology check
- Less code: a deterministic download script is unnecessary, because agents handle yt-dlp quirks better than a frozen script does. The only code is the tool shim: spawn, validate, cache-hit.
- State: the frames are cache. Open issue: the effect's plan references gitignored frames. Lean towards committing the 2-4 key frames next to the effect (small, and useful for later regressions).
- Verify is the real value. It needs determinism in the template: seeded RNG and fixed dt, so that "effect at t=0.25s" can be rendered and compared against `frames/`.

## Blockers (template)
- Screenshot/preview harness: render effect X from camera Y at offsets [t...] to png. Blocks verify.
- VFX conventions: a deterministic, data-driven effect format. Blocks implement.
- Runtime: how a tool spawns a subagent (`runtime/runtime.py` is pseudocode).

## Open
- Does the frames-subagent also do the layer breakdown, or does the ref-agent? Lean towards the ref-agent: it must see the frames to implement anyway.
- Unverified: YouTube blocking VPS/datacenter IPs. Might need a cookiefile.

## Files
- tools/ref.py, tools/REF.md: obsolete spike. Delete once the user confirms. Its gotchas are captured above.
- requirements.txt (yt-dlp[default]), runtime/runtime.py
