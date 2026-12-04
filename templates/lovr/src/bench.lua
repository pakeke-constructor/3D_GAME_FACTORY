-- Budgets for `lovr . --bench` (skills/render.md). Counts are deterministic and fail the run; timings only fail if set.
return {
  draws = 500, -- per frame, all passes
  vramMB = 512, -- buffer + texture memory
  -- frameMs = 8, -- CPU p99; leave off on GPU-less machines (software Vulkan timings are meaningless)
}
