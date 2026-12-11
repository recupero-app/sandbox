# Test fixtures

Used by `.github/workflows/ci.yml` to cover the extension points. Not part
of the sandbox itself.

| Path | Covers |
| --- | --- |
| `scenarios/` | An external scenarios folder (`SANDBOX_SCENARIOS_DIR`, action input `scenarios-path`). Its `default` clashes with `scenarios/default` on purpose: the external one must win. |
| `compose.override.yaml` | An extra Compose file (`COMPOSE_FILE`, action input `compose-files`). It mounts `nginx/fixture.conf` into the Baïkal mock. |
| `nginx/fixture.conf` | An nginx snippet that answers `GET /sandbox-fixture` with HTTP 200. |
