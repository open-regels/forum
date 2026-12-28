# Production on Azure

`community.open-regels.nl`, in the subscription "Platform Regelbeheer 2025 - C1427", resource group
`rg-open-regels-forum-prod`. About €30 per month excluding VAT (list prices of 28 December 2026).

| Resource | Notes |
| --- | --- |
| App Service, Linux B1 | One instance; Answer keeps sessions in a local file. No slot, so an update is a short interruption |
| PostgreSQL 17, B1ms, 32 GB | Private network only, TLS checked against its certificate, 14 days of backups |
| Storage account | File shares for uploads and sessions; reachable from the app's subnet only |
| Key Vault | Passwords of the database, the administrator and the mail account |
| E-mail Communication Service | Sends from `noreply@mail.community.open-regels.nl` |
| Two identities | One reads the secrets for the app, one lets GitHub change the image of this app |

## First time

You need Owner on the subscription, `az` (signed in), `jq` and `dig`.

1. Merge to `main`. The workflow `Deploy` builds the image and skips the deployment.
2. Make the package `forum` public in the packages of the organisation on GitHub.
3. `deploy/azure/deploy.sh <e-mail address of the administrator>`. It shows what it will do and asks first.
4. Run it again once `dig community.open-regels.nl` answers. This adds the host name and certificate.
5. `deploy/azure/mail.sh`. This verifies the mail domain, makes an account in Entra that may send, and
   applies the theme.
6. On GitHub, limit the environment `production` to the branch `main`, and set the variables
   `AZURE_CLIENT_ID` (`deployClientId` in the output of step 3), `AZURE_TENANT_ID` and
   `AZURE_SUBSCRIPTION_ID`.

## After that

- **New version:** every merge to `main` deploys. The workflow waits until the new build answers.
- **Look, topics, rules:** run `scripts/apply-theme.py https://community.open-regels.nl` with
  `FORUM_ADMIN_EMAIL` and `FORUM_ADMIN_PASSWORD`. A deployment does not do this.
- **Infrastructure:** change the Bicep files and run `deploy.sh`.
- **Every year:** run `mail.sh` again; the password of the mail account expires after a year.

## While the forum is under construction

The notice at the top is in `theme/header.html`. `scripts/apply-theme.py` keeps search engines out.
Remove both at the launch.
