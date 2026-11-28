# Air Quality AM: auto refresh — plan

**Spec:** `docs/superpowers/specs/2026-11-28-air-quality-auto-refresh-design.md`

One task, `air-quality-am/contents/ui/main.qml` and `air-quality-am/README.md`.

- Fetch interval: 60000 ms while `failed`, otherwise 600000 ms.
- When `stale` turns true, run one extra request. A new command string
  (`generation` counter in a trailing shell comment) guarantees a real run,
  not cached data of the same source.
- Tests first, on a scratchpad stand with short timers: retry after failure,
  back to the normal interval, extra request on staleness, no hammering when the
  site itself is stale, wake without network, place switch while failing.
  Then all earlier checks.
