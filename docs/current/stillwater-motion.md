# Tensor bar motion

- Verified: On Tensor, `user/.config/quickshell/tensor/components/DetailHover.qml` at bc15087 gates SSD, CPU, memory, GPU and network detail windows on Motion.quick (140 ms). Live pointer sweeps and held hovers against a stable background distinguished transit from intentional opening. The GPU and system pin conditions bypass dwell, checked by `shared/tests/test_tensor_stillwater_motion.py`.
- Verified: In the Tensor Hyprland session, unmapping these cards did not mean an instantaneous visual cut. Pixel differences persisted at the 40 ms exit sample and returned to background noise by 280 ms. `hyprctl animations` reported layersOut and fadeLayersOut enabled; no second QML exit timer was added.
- Verified: Tensor workspace changes and a GTK test window’s fullscreen round trip restored tiled logical geometry on both DP-5 (160 Hz nominal) and rotated DP-3 (60 Hz nominal), checked via Hyprland activewindow and monitor readback. This checks geometry, not frame pacing.
