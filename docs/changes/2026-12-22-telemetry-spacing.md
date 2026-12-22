# Tensor — even spacing between telemetry groups

Published c251fc3daf55f664edc1f759cbbc995e759aa0c7 on feat/tensor-desktop-glass-20261213. Equal container padding left variable whitespace after short values. Fixed 24 px slots with horizontal fitting, right-aligned terminal values and per-group padding compensate for that whitespace. The globe artwork is unchanged. See `docs/current/tensor-desktops-and-audio.md` for component locations.

Compared all three deployed components to the worktree. Repeatedly sampled the DP-5 bar interior at the live scale, excluding the rim and counting blank columns between the last bright text pixel and the next icon. All three gaps measured 18 px in successful samples. This is a rendered check for the sampled font, scale and values, not a guarantee across themes. Checked 5, 35 and 100 in isolated QML for fit, added an alignment regression, and ran 22 Stillwater and 67 Quickshell tests successfully. Bar active with no restarts.

Rollback: revert the implementation and restore the three matching indicator components from 3a75f2c after checking for intervening changes. Verify bar reload and label fit.
