# Tensor notification API

This feature adds a loopback-only authenticated HTTP-to-SwayNC bridge, using the existing notification daemon via D-Bus and /usr/bin/notify-send. HTTPS is supplied by Tailscale Serve, **not** by this Python service. No secrets are tracked.

**Deployment authority:** iragonforce/ops remains the canonical infrastructure source. Review the live host and ops before applying this public Tensor snapshot. Do not automatically deploy from the public repo.

## Endpoints

GET http://127.0.0.1:8787/healthz returns {"status":"ok"} for local health checks.

POST http://127.0.0.1:8787/v1/notifications requires a Bearer token in the Authorization header and Content-Type: application/json.

Example:

    {
      "source": "n8n/github",
      "title": "GitHub push",
      "body": "iragonforce/tensor: main updated",
      "urgency": "normal",
      "expire_ms": 10000,
      "dedupe_key": "github-delivery-id"
    }

title is required (180-character maximum); body is optional (4096 characters); source defaults to remote (80 characters maximum); urgency is low, normal, or critical; expire_ms is an integer from 0 to 300000. Optional dedupe_key (128-character maximum) suppresses repeats for ten minutes in process memory, scoped by source. There is no durable queue. HTTP 202 indicates that notify-send accepted the event, not proof of a visible desktop popup.

## Manual deployment (on tensor; only after reconciling with ops)

1. Install the reviewed script from user/.local/bin/hyprland-notify-api into ~/.local/bin/hyprland-notify-api with mode 0755. The existing user service ~/.config/systemd/user/hyprland-notify-api.service already has an ExecStart entry targeting this executable with the serve argument.
2. Run ~/.local/bin/hyprland-notify-api init to generate a private token at ~/.local/state/hyprland-notify-api/token (mode 0600). Do not commit, log, or paste its contents. init is idempotent.
3. Run systemctl --user daemon-reload and systemctl --user enable --now hyprland-notify-api.service. Check curl -fsS http://127.0.0.1:8787/healthz.
4. Send a local smoke test:

       token="$(cat "$HOME/.local/state/hyprland-notify-api/token")"
       curl --fail-with-body --silent --show-error \
         -H "Authorization: Bearer ${token}" \
         -H 'Content-Type: application/json' \
         -d '{"title":"Tensor API test","body":"Delivered over local HTTP"}' \
         http://127.0.0.1:8787/v1/notifications
       unset token

5. Inspect tailscale serve status before choosing a free HTTPS port. For example, if 8446 is unoccupied: sudo tailscale serve --bg --https=8446 http://127.0.0.1:8787. Verify the HTTPS URL shown by tailscale serve status from another connected device. Use Serve, not Funnel; restrict access via Tailscale policy.

**Do not overwrite an existing Serve port mapping.**

## n8n forwarding (after HTTPS succeeds)

Add a parallel HTTP Request node in the Nexus GitHub webhook workflow. Use the verified private HTTPS URL ending in /v1/notifications, POST JSON with title/body/source n8n/github, and set dedupe_key from the GitHub delivery ID. Put Authorization: Bearer <token> in an n8n credential, not in source or workflow exports. Keep Photon delivery independent of this new branch. Verify container Tailscale routing, DNS, and TLS trust first.

## Existing capture hook

The existing hyprland-notify-swaync-capture script posts to /hooks/swaync on port 8787. This is an older *capture* integration, not a notification injection endpoint; it remains untouched/inactive. Do not redirect it to /v1/notifications because that could create a loop. Reconcile its purpose separately.

## Tests

    python3 -m unittest discover -s shared/tests -p test_tensor_notification_api.py -v

## Compact notification with click-to-expand (Tensor, DP-5)

The API keeps **SwayNC** as the desktop notification daemon. When the
standalone `~/.config/quickshell/tensor-notification-details/shell.qml`
viewer is installed and `quickshell` is on PATH, remote notifications show
a **maximum of three preview lines** in the existing 320px SwayNC popup.
SwayNC's configured hover style and DP-5 pinning stay unchanged.
Clicking a notification invokes its **default** action and opens a
**separate Quickshell details panel** on DP-5, containing the full body.
Close using the × button or Escape.

- No `NotificationServer` is created by Quickshell; notification delivery,
  SwayNC history/control-center, and n8n/BWS credentials stay unchanged.
- The original popup retains the caller's timeout (Checkmk: 3000 ms; GitHub:
  uses whichever timeout is currently configured in n8n).
- The HTTP handler does not wait for the user to click. A daemon thread waits
  briefly for the action; if the popup expires or is dismissed, no viewer opens.
- If Quickshell or the viewer file is missing, the API falls back to the
  original full-body SwayNC notification.
- The expanded body is passed through the same-user process environment, **not**
  via shell arguments or a saved notification file; avoid including highly
  sensitive values in notification messages. As with other apps run by the same
  account, this text can be read by same-user processes while the viewer runs.
- The popup preview is truncated before SwayNC receives it. SwayNC history
  therefore stores the preview, not the full body. To read the full body, click
  the notification before its timeout. This feature is not a replacement for
  persistent alert history.

Test locally without exposing the bearer token:

```bash
capture bash -c 'notify-send --app-name="tensor-test" --expire-time=3000 --action=default=Expand "Click test" "Select the popup"; echo "Action: completed"'
```

For full integration testing, send a local authenticated test POST with a
long body to `http://127.0.0.1:8787/v1/notifications`, and click it while
visible. Do not change any BWS or n8n configuration for this feature.

## Fast, animated expansion (warm details panel)

The optional user service `quickshell-notification-details.service` starts
a *hidden*, preloaded Quickshell panel in the current desktop session. It opens
on DP-5 with a **145 ms** fade, slight scale and upward-slide transition, and
closes in **160 ms**. Clicking SwayNC's default action sends the **complete**
notification payload over an AF_UNIX socket in `$XDG_RUNTIME_DIR`.
This avoids launching a full QML process on each click and avoids putting
message content into `argv` or a persistent file.

If the preloaded service or socket is unavailable, the original on-demand
Quickshell viewer remains the fallback, so a broken/prevented service should not
interrupt SwayNC or n8n notifications. This service **does not** own
`org.freedesktop.Notifications` and must not replace SwayNC.

Install the reviewed service at
`~/.config/systemd/user/quickshell-notification-details.service`, then run:

    systemctl --user daemon-reload
    systemctl --user enable --now quickshell-notification-details.service
    systemctl --user status quickshell-notification-details.service

The expected socket path is
`$XDG_RUNTIME_DIR/tensor-notification-details.sock` (inside the
0700 per-user runtime directory). Stop/disable the warm service to revert to
cold-start expansion; the notification API needs no restart in that case.

No changes to BWS, n8n workflows, SwayNC's DP-5 setting, or notification
expiration are necessary.

## Dismiss the expanded panel on pointer exit

The expanded details card closes with the same **160 ms fade** when the
mouse leaves its bounds. A Qt Quick `HoverHandler` observes the card without
intercepting the close button or scrolling interactions.

The card only arms pointer-exit dismissal **after the pointer has entered
that particular expanded panel**. This prevents the panel from closing
immediately if the original compact SwayNC notification was clicked at a
different screen position. Explicit × and Escape dismissal still work.

Only the standalone Quickshell details viewer needs restarting:
`systemctl --user restart quickshell-notification-details.service`.
The notification API, SwayNC, and n8n workflows remain unchanged.

