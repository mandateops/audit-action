# mandateops GitHub Actions

Composite actions that run the `mandateops` CLI inside your own GitHub Actions runners. Your tests never run on our servers. They live here until they move to their own repository; the paths below assume that repository is `mandateops/audit-action`.

| Action | Does |
| --- | --- |
| `setup` | Installs a pinned CLI from its release tarball, checked against a SHA-256, and puts `mandateops` on the `PATH` |
| `run` | Installs the CLI, runs your test command, writes `mandateops-summary.json`, the job summary and annotations, keeps the runs as an artifact, and fails the job on the results you choose. It never holds an agent key |
| `upload` | In a separate job, uploads the runs from that artifact to your workspace with an agent key |

Copy [`templates/mandateops-audit.yml`](templates/mandateops-audit.yml) into `.github/workflows/`. It uses two jobs on purpose: code that runs in a job can reach every later step of that job (through `$GITHUB_ENV`, `$GITHUB_PATH` or the files it can write), so the job that runs your tests never holds the key. The upload job starts on a fresh runner with a freshly installed CLI, and runs only for pushes to `main`.

## Inputs of `run`

| Input | Default | Meaning |
| --- | --- | --- |
| `version` | required | Exact CLI version, `X.Y.Z` |
| `command` | required | Your test command, run under `bash -euo pipefail` |
| `working-directory` | `.` | Where the command runs, inside the workspace |
| `runs-directory` | runner temp | Where runs are written (passed to the SDK as `MANDATEOPS_RUNS_DIR`); must be empty and outside `working-directory`, so only this job's runs are judged |
| `expected-runs` | empty | How many runs the command should make; any other count fails the job |
| `fail-on` | `violation,unknown,operational_failure` | Results that fail the job when any run has one; cannot be empty |
| `artifact-name`, `artifact-retention-days` | unique per job and matrix leg; `14` | The run bundle artifact. A re-run replaces it. `settings.env` and `compose.log` are left out |
| `sha256`, `archive`, `release-url` | from the action | Override the checksum, install from a local tarball, or change where tarballs are downloaded |

Outputs: `verdict` (the worst result: `conformant`, `unknown`, `violation`, `operational_failure`, or `none` when no run was made), `run-ids`, `summary-path`, `record-paths`, `artifact-url` and `artifact-name`.

The job fails when any run's result is in `fail-on`, when no run was summarised or not as many as `expected-runs`, or when the command itself failed. A run that cannot be verified counts as an operational failure, never a pass.

## Inputs of `upload`

| Input | Default | Meaning |
| --- | --- | --- |
| `version` | required | Exact CLI version, `X.Y.Z` |
| `runs-directory` | required | The downloaded run bundle |
| `agent-key` | required | A secret holding an agent key with "Can record runs" |
| `api-url` | empty | Workspace API base; empty uses the CLI's built-in default, https://api.getmandateops.com. An inherited `MANDATEOPS_API_URL` is ignored |
| `upload` | `auto` | `auto`, or `required` to fail the step unless every run uploads |

The key is masked and read only by `mandateops upload`, from the environment; it is never a command argument or written to files, outputs or the summary. Runs started from a fork, or whose event cannot be read, never upload. An upload sends at most 100 runs and stops after 10 minutes. On GitHub Actions, `mandateops upload` also sends where each run came from (repository, commit, ref, pull request and workflow run); the dashboard links to them as the uploader's claim.

Output: `upload-status`: `uploaded`, `skipped-disabled`, `skipped-fork`, `skipped-no-key`, `skipped-no-runs`, `skipped-unverified`, `unreachable`, `unauthorized`, `limit-reached`, `rejected` or `error`.

## What the result is worth

A verdict is only as trustworthy as the code that produced it. The runs are made by your test command in your runner, so a hostile test suite or dependency could forge them or make the job pass, as it could with any CI test result. Keeping the key in its own job protects the key, not the verdict. The workspace stores uploaded runs as your own report and re-runs nothing.

Never use `run` with `pull_request_target`, or with `workflow_run` triggered by pull request code: both give untrusted code a privileged context.

## Limits

- Linux runners only: hosted macOS runners have no Docker. Self-hosted runners should be ephemeral; each job unpacks a fresh, verified CLI.
- The default `release-url` points to the published CLI release. For reproducible use, set `archive` and `sha256` only when intentionally installing a locally built tarball from `make package`.
- If the run step fails before any run is written, the artifact step finds nothing and only warns; the job still fails.
- Every third-party action in the template is pinned to a commit SHA; keep them pinned when you copy it.

## Testing

`make actions-check` runs the scripts with GitHub's environment simulated. It is a local check: it needs Docker, a tarball from `make cli-install` and a verified violation run under `runs/`. It covers the checksum refusal, that the test command never sees a key, the empty runs directory, the summary, every upload decision, the report and the verdict rules. The YAML itself is exercised only on a real runner; `actionlint` and `zizmor` check it statically.
