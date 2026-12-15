# Correlate GPU and power events

- Verified: `power-state logs` on Tensor showed the scheduler `IDLE` when completed visual standby was observed, matching the scheduler CLI. The live state machine is `USER`, `IDLE`, and `ACTIVE` only; an existing lease takes priority over standby.
- Verified: the deployed `power-state gpu-jobs --kind` command read existing TTS, MinerU, Qwen and embedding receipts with UTC timestamps. Scheduler and worker audit events omit input, output and process details. Reclamation log results describe actual attempts, not a wipe of VRAM.
- Verified: the snapshot passed 36 focused queue, lease/reclamation and VRAM tests. A live job or reclaim was not forced to exercise the new event hooks.

See Ops `docs/changes/2026-12-15-gpu-power-logs.md` for source baselines and rollback.
