# Tensor — bar interaction timing

Published bc15087e452625c5b8c5dcbb764d773b131da2d3 to feat/tensor-desktop-glass-20261213. Before the change, moving across indicators briefly mapped unwanted detail cards. Keep immediate button feedback but require deliberate hover before mapping. Audio controls use shared radii and Quick color transitions. Hyprland motion and capture policies stay unchanged.

See `docs/current/stillwater-motion.md`. An isolated Quickshell compile and production reload succeeded. At six responding bar positions a 42 ms sample dropped from thousands of changed pixels to background noise, while cards appeared at 365 ms. Rapid sweep stayed at noise. Both original workspaces were restored. Stillwater (11) and Quickshell (66) unittest discovery passed, as did Gitleaks. Pin and audio actions were not exercised interactively. Fresh login and physical hotplug remain separate checks.

Rollback: compare the five changed components with the installed files and restore their 276b73d versions together before removing the unused DetailHover.qml. Confirm a clean Quickshell reload and repeat the sweep.
