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
