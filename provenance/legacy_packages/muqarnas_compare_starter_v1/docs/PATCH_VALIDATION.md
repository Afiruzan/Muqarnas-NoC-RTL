# Patch validation record

Date: 15 November 2026

The patch was applied to a fresh, extracted copy of the BookSim2 source included in the user's archive (not to the user's VM).

Checks completed:

- The installer created timestamped backups for `networks/anynet.cpp`, `networks/anynet.hpp`, and `main.cpp`.
- `make -j2` completed successfully after applying the patch.
- The generator validated the exact PE/domain mapping and emitted 21-router / 16-terminal Tree and Express graphs.
- The BookSim tree-only and express smoke configurations both exited with status 0 after the exit-code fix.
- Both smoke logs contained packet-latency and total-runtime completion markers; no instability marker was found.

This test is limited to software build, graph parsing, routing callback execution and simulator completion. It is not a statistically meaningful performance experiment, does not replay the RTL trace, and is not evidence of superiority.
