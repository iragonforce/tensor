# Tensor — shared window mode cycle

Implementation 4a17f175eaa61a0adf7b927fe31087b75df22743 on feat/tensor-desktop-glass-20261213 replaces the two-state Super+F binding with a shared keyboard and double middle-click cycle. See `docs/current/tensor-desktops-and-audio.md` and `user/.config/hypr/hyprland.lua:323-380`. The floating size cache prevents repeated cycles from returning a nearly fullscreen float. Native drag is disabled in fullscreen. Local paste bindings were left unchanged.

Both source and live Lua passed luac and compositor verification. After reload, virtual inputs moved floating test clients and cycled each mode on both monitors with isolated fullscreen, original desktop return and independent monitor state. A first mixed-window test targeted the overlapping float rather than the tile; restored the desktop and repeated with isolated test windows. Class-matched probes verified both wheel exceptions without submitting text. Physical mouse behaviour and paste delivery were not tested. 20 Stillwater and 66 Quickshell tests passed. No compositor config errors.

Rollback after exiting fullscreen: reverse the cycle hunk from 4a17f17 in the live Lua, preserving local customizations. Verify configuration, reload and inspect bindings and config errors. Revert the source and regression check together.
