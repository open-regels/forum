# Pipeline supply-chain posture

Policy: nothing a pipeline downloads or runs may float. Use a commit hash, a digest or an
exact version wherever one exists.

This repository follows the
[IOU controls](https://iou-architectuur.open-regels.nl/contributing/controls/). `acc` is the
integration branch and `main` is production. There is no acceptance environment for now
(decided on 28 December 2026).

CI holds no password for Azure: the job `deploy` signs in with a token that GitHub issues for the
environment `production`, which only the branch `main` may use.

## Manual prerequisites

For an admin of the `open-regels` organisation. Tick them off here, with the date.

- [x] `SEMGREP_APP_TOKEN` is a repository secret (28 December 2026).
- [x] Renovate's onboarding pull request (#2) is closed (28 December 2026).
- [x] Dependabot alerts are enabled (28 December 2026). Renovate's fast route for security fixes
      needs them.
- [x] Secret scanning and push protection are enabled (28 December 2026).
      Check: `gh api repos/open-regels/forum --jq .security_and_analysis`
- [x] The issue labels `security`, `dependencies` and `ci` exist (28 December 2026).
- [x] The rulesets are active (28 December 2026)
      (see [Rulesets](#rulesets)).

## Pinned

| Dependency | Pin | Maintained by |
| --- | --- | --- |
| GitHub Actions | commit hash, in `.github/workflows/` | Renovate |
| Images of Answer, Python (build only) and PostgreSQL | tag and digest, in `build/Dockerfile` and `deploy/docker-compose.yml` | Renovate; minor and major versions of Answer wait for approval |
| Go (build only) and `lib/pq` | tag and digest in `build/Dockerfile`; `build/prepare/go.mod` and `go.sum` | Renovate |
| Bicep | version, in `deploy/azure/deploy.sh` | by hand |
| PyYAML (build only) | version and hashes, in `build/requirements.txt` | Renovate |
| Noto Sans | `@fontsource-variable/noto-sans` 5.3.1, copied to `theme/fonts/` | by hand |
| Icon | copy of the avatar of the GitHub organisation `open-regels`, in `theme/images/` | by hand |
| Node.js | `node-version` in `zizmor.yml` | Renovate |
| zizmor | `version` in `zizmor.yml` | Renovate; merge the action's update first |
| semgrep | `semgrep==` in `semgrep.yml` | by hand |
| Renovate's validator | `renovate@` in `zizmor.yml`; its dependencies by date, with `npm_config_before` | by hand, both together |

Not pinned, on purpose: `docker`, `jq` and `curl` in CI come with the `ubuntu-24.04` image of
GitHub. The dependencies of semgrep are not pinned either, only semgrep itself.

## Checks

| Check | Workflow | Covers |
| --- | --- | --- |
| `audit` | `zizmor.yml` | the workflows, `renovate.json`, and a digest on every image in `build/` and `deploy/` |
| `scan` | `semgrep.yml` | Semgrep Code and Supply Chain |
| `test` | `ci.yml` | a clean clone gives a working forum: right version, in Dutch, administrator can log in, and the theme applies twice |

They run on every pull request and on `acc` and `main`, without a filter on branches or paths,
so no pull request can skip them. Required checks match by job name: renaming a job means
changing the rulesets.

Pull requests from a fork get no secrets, so `scan` fails for them. A contributor pushes a
branch to this repository instead.

## Build provenance

Follows [Build Provenance](https://iou-architectuur.open-regels.nl/contributing/build-provenance/)
of the IOU documentation. All of it is in `deploy.yml`, on a push to `main`:

1. **Stamp.** The commit and the run number go into the image, in the Dutch language file.
2. **Sign.** The image goes to GHCR with a signed provenance attestation and an SBOM of everything in it.
3. **Check.** The job `deploy` refuses an image unless `deploy.yml` signed it, on `main`, for this
   commit. Azure gets the digest and never a tag.
4. **Wait.** The deployment succeeds only when the forum itself reports this commit.
5. **Show.** The bottom of every page says `build <commit> · #<run>`. A build without both values,
   such as one on your own machine, says `lokale build`.

Check production yourself. You need `az`, `gh` and `jq`, all signed in where needed:

```bash
# The build that answers
curl -s -H 'Accept-Language: nl_NL' https://community.open-regels.nl/answer/api/v1/language/config \
  | jq '.data.ui | {forum_build, forum_run}'

# The image that Azure runs, and who built it from what
image=$(az webapp config show --subscription "Platform Regelbeheer 2025 - C1427" \
  -g rg-open-regels-forum-prod -n open-regels-forum-prod --query linuxFxVersion -o tsv)
gh attestation verify "oci://${image#DOCKER|}" --repo open-regels/forum --source-ref refs/heads/main

# What is in it
docker buildx imagetools inspect "${image#DOCKER|}" --format '{{ json .SBOM }}' \
  | jq -r '.SPDX.packages[] | [.name, .versionInfo] | @tsv'
```

Not covered: Azure does not check the signature itself, so someone with rights on the App Service
can still run another image. The look and the topics are not part of the image; they are applied by
hand with `deploy/azure/mail.sh`.

## Rulesets

`.github/rulesets/acc.json` and `main.json` are the source. Both require a pull request with a
merge commit and the three checks, and forbid deleting or force-pushing the branch. Nobody can
bypass them.

Create them once:

```bash
gh api -X POST repos/open-regels/forum/rulesets --input .github/rulesets/acc.json
gh api -X POST repos/open-regels/forum/rulesets --input .github/rulesets/main.json
```

After a change of a file, update the ruleset with `PUT` and its id.

## Controls that come later

These need something that does not exist yet.

| Control | When |
| --- | --- |
| Dependency register, lockfile review, 14-day cooldown on lock files, daily audit, quarterly review | with the first plugin, which brings Go and npm dependencies |
| Per-file coverage floor; lint, format and type check; git hooks | with the first plugin |
| Scan of the image for known vulnerabilities | not planned yet |
| End-to-end tests | with the theme and the login |
| SBOM per release in git, `/bump-release`, GitLab mirror | with the first release number |
