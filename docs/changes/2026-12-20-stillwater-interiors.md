# Tensor — Stillwater application controls

Published 036a7d503a6d3a6a90bb355c74f7099c107ce2ea on feat/tensor-desktop-glass-20261213. Aligned Zen tab, toolbar and address controls and GTK 3 transient surfaces with the shell palette. Used native desktop theme controls for Hermes without changing layout. Browser profile contents remain local.

See `docs/current/stillwater-interiors.md` for live checks. Run unittest discovery under shared/tests for `test_tensor_stillwater*.py` and `test_tensor_quickshell*.py`: 8 and 66 passed respectively. Gitleaks and staged whitespace checks passed. Loading CSS does not prove every hover, focus, private window, tooltip or transition state. No fresh login or cable test performed.

Rollback: close Zen normally, remove only the matching new chrome stylesheet and the added stylesheets preference from user.js, then reset the equivalent preference in about:config if previously unset. Restore the GTK file from c1491a3 after comparing for newer edits; restart affected clients. Choose the desired prior accent and mode in Hermes appearance controls. No application database restore required.
