# GitHub Actions workflow

This repository provides a reusable workflow and composite actions for running a caller-supplied test command on an Ubuntu runner. Local runs retain evidence as an artifact; an optional second job can upload that artifact. Hosted mode submits named scenarios and waits for their result.

The workflow does not replace the caller's tests. A result is limited by the test command, the runner, the dependency versions, and the evidence that the command produces.

## Requirements

- GitHub Actions with an Ubuntu runner and Docker when `compose-file` or a backend is used.
- The `v1` release tag for this repository. For an immutable pin, replace `@v1` with the full SHA of the commit referenced by the `v1` tag.
- A caller-supplied test command in local mode, or scenario names and an API key in hosted mode.

```yaml
jobs:
  mandateops:
    uses: mandateops/audit-action/.github/workflows/audit.yml@v1
    with:
      action-ref: v1
    secrets:
      api-key: ${{ secrets.MANDATEOPS_API_KEY }}
```

| Input | Default | Description |
| --- | --- | --- |
| `mode` | `local` | `local` runs the caller suite; `hosted` submits scenarios. |
| `command` | empty | Local test command. Required in local mode. |
| `compose-file` | empty | Optional caller-workspace Compose file. |
| `start-command` | empty | Optional backend start command. |
| `scenarios` | empty | Comma-separated hosted scenario names. |
| `working-directory` | `.` | Local command directory. |
| `cli-version` | `0.7.33` | Exact npm CLI release. |
| `runner` | `github-actions` | Hosted runner selection. |
| `fail-on` | `FAIL` | Verdict that fails the workflow. |
| `action-ref` | this repository's run commit | Commit of this workflow. Set it to the SHA in your `uses:` line, because a called workflow cannot read its own commit. |

| Output | Description |
| --- | --- |
| `verdict` | Final verdict. |
| `run-id` | Local run id or hosted job id(s). |
| `dashboard-url` | Dashboard URL returned by the service, or the dashboard home. |

Local mode starts the optional backend, runs the caller command, stores evidence, and uploads it from a separate job when `api-key` is available. Hosted mode submits each named scenario and follows it to completion. A missing key skips local upload cleanly; fork pull requests are also prevented from uploading. Hosted mode requires a key.

The example uses `@v1` for readability. For production workflows, pin the reusable workflow and lower-level actions to the full commit SHA resolved from the `v1` tag; the tag's commit is the authoritative value to copy. The lower-level [`setup`](actions/setup), [`run`](actions/run), and [`upload`](actions/upload) composite actions remain available for advanced workflows.

## Tests and CI

The repository CI runs actionlint, ShellCheck, a secret scan, and a self-test caller for the reusable workflow. The self-test uses [`fixtures/tiny`](fixtures/tiny). The deterministic component check can be run locally:

```sh
bash actions/test/check.sh
```

The YAML and workflow execution still require a GitHub Actions runner; the local check does not emulate GitHub's workflow service.

### Commit hooks

Install the repository hook path once per clone:

```sh
git config core.hooksPath .githooks
```

The pre-commit hook runs actionlint and ShellCheck over the shipped scripts.

## Limitations

- The workflow records the outcome of the supplied test command; it cannot establish that the test suite is complete or honest.
- A separate upload job protects the upload credential from the test job. It does not make the retained evidence confidential or independently validate it.
- Linux runners are required for the documented Compose path.
- Release archives and their checksums are supplied by the release process.

## Licence

Apache-2.0. See [LICENSE](LICENSE) and [NOTICE](NOTICE).
