# docker-rustic-backup

[rustic](https://github.com/rustic-rs/rustic) on a cron schedule in a container, backing up to an S3 bucket
(MinIO, Garage, AWS…). A replacement for `mazzolini/restic`.

Image: `ghcr.io/eretuk/docker-rustic-backup:<version>` (linux/amd64, linux/arm64), Debian trixie-slim base.

## Roles

`CONTAINER_ROLE` picks what the container does:

| Role | What it does |
|---|---|
| `backup` (default) | cron runs `backup.sh`: init the repository if needed, `rustic backup $BACKUP_PATHS`, optional cache cleanup |
| `prune` | cron runs `prune.sh`: `forget $PRUNE_POLICY`, `prune`, `check $CHECK_ARGS` |
| `restore` | stays idle; run `docker exec -it <container> /usr/local/bin/restore.sh` for an interactive restore |

On start the container writes `/etc/rustic/rustic.toml` (opendal S3 backend) and creates the bucket if it does not
exist (plain S3 API calls signed by `curl --aws-sigv4`, path-style URLs; no MinIO client needed).

## Environment

| Variable | Role | Notes |
|---|---|---|
| `RUSTIC_PASSWORD` | all | repository password, required |
| `S3_ENDPOINT`, `S3_BUCKET`, `S3_REGION` | all | region defaults to `us-east-1` |
| `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY` | all | S3 credentials |
| `CRON_SCHEDULE` | backup, prune | e.g. `0 */12 * * *` |
| `BACKUP_PATHS` | backup | space-separated paths inside the container |
| `RANDOM_DELAY_SECONDS` | backup, prune | random sleep before the run, so many hosts don't start at once |
| `PRUNE_POLICY` | prune | default `--keep-last 3 --keep-daily 7 --keep-weekly 4 --keep-monthly 12` |
| `CHECK_ARGS` | prune | default `--read-data --read-data-subset 10%` |
| `CACHE_CLEANUP_DAYS` | backup, prune | delete cache files not read for N days (0/empty = off) |
| `N8N_WEBHOOK_URL` | backup, prune | gets `{"hostname","status","message"}` |

Notification `status` is `success`, `failure`, or `warning`. `warning` means the snapshot was saved but rustic could
not read some source files (exit code 3).

Mount a volume at `/root/.cache/rustic` for the cache. See [docker-compose.example.yml](docker-compose.example.yml).

## Versions, builds and releases

- `Dockerfile` pins `RUSTIC_VERSION` (bumped by Renovate); the download is checked against its published sha256 sum.
- **Pull requests** are built for both platforms and smoke-tested (rustic runs, curl supports SigV4, scripts parse). Nothing is pushed.
- **Merge to `main`** that touches `Dockerfile` or `*.sh` → [release.yml](.github/workflows/release.yml) tags the next
  patch version (`v0.2.15` → `v0.2.16`), creates a GitHub release, and pushes `:<version>` and `:latest`.
  Add `[skip release]` to the commit message to merge without releasing.
- **Minor/major release**: push the tag yourself (`git tag v0.3.0 && git push origin v0.3.0`).
- **Rebuild an existing tag** (for example to pick up Debian security updates): Actions → build → Run workflow →
  `ref` = the tag.
- Renovate merges GitHub Actions updates, Debian digest updates and rustic patch releases by itself once the PR build
  passes. rustic minor versions (0.12 → 0.13) wait for a human.
