# Community forum of regels.overheid.nl

A Q&A forum for people who model, publish and apply rules. It runs on
[Apache Answer](https://answer.apache.org) with a theme and plugins, without a fork.

**Status:** phase 0 (verification) is done. There is no theme, plugin or deployment yet. Read
[docs/verification.md](docs/verification.md) for what Answer can and cannot do, and which
decisions are open.

## Versions

| Component | Version | Pinned in |
| --- | --- | --- |
| Apache Answer | 2.0.4 | `deploy/docker-compose.yml`, by tag and digest |
| PostgreSQL | 17 | `deploy/docker-compose.yml`, by tag and digest |

## Run locally

You need Docker with Compose.

```bash
docker compose -f deploy/docker-compose.yml up -d
```

The first start takes about ten seconds. Then open <http://localhost:9080> and log in with
`beheerder@example.org` and `local-only-admin`.

These are throwaway credentials, and the forum only listens on your own machine. To change them
or the port, copy `deploy/.env.example` to `deploy/.env` before the first start.

Known problem: on a new installation the first registration by email fails with a database error.
Try again and it works. [Why](docs/verification.md#the-first-registration-fails-on-postgresql).

Stop the forum with `down`. Add `-v` to delete its data as well:

```bash
docker compose -f deploy/docker-compose.yml down
```

## Layout

| Path | Contents |
| --- | --- |
| `deploy/` | Local stack |
| `docs/verification.md` | Phase 0: what Answer supports, with evidence |

The design handoff is in `docs/community-forum-handoff/` on the machines of the developers. It is
input, and is deliberately not in git.

## Branches

`acc` is the default branch. Work happens on a branch per phase.

## Licence

[EUPL-1.2](LICENSE). Apache Answer itself is licensed under Apache-2.0.
