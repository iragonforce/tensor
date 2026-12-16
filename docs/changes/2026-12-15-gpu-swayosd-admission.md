# Verify the local SwayOSD context before GPU admission

- Verified: the deployed adapter matched the installed SwayOSD binary and the active Wayland seat using its process scope and logind. Other or unverifiable compute identities remain blocked. The reclaimer preserves SwayOSD.
- Verified: Tensor's real standby preflight drained the wallpaper GPU contexts and left SwayNC and SwayOSD running unchanged, with no unowned compute remaining. No queued job was started. Fifty-one focused tests passed.

See Ops `docs/changes/2026-12-15-gpu-swayosd-admission.md` for deployment and rollback.
