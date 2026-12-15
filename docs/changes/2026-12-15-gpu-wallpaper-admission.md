# Distinguish supervised desktop contexts from unowned GPU compute

- Verified: Tensor's deployed NVIDIA and `/proc` checks identified mixed compute/graphics contexts from the supervised wallpaper service and SwayNC. The exact UID, executable and systemd cgroup checks do not exempt unknown compute. Only SwayNC may remain after wallpaper stops.
- Verified: the scoped drain removed both wallpaper contexts, preserved SwayNC, and the deployed desktop preflight passed while Tensor was in standby. No GPU job was started by verification. The fifty focused admission, reclaim, probe and lease tests passed.

See Ops `docs/changes/2026-12-15-gpu-wallpaper-admission.md` for guarded deployment, queue handoff and rollback.
