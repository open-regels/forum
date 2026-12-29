# Production on Azure

`community.open-regels.nl`, in the subscription "Platform Regelbeheer 2025 - C1427", resource group
`rg-open-regels-forum-prod`. About €30 per month excluding VAT (list prices of 28 December 2026).

| Resource | Notes |
| --- | --- |
| App Service, Linux B1 | One instance; Answer keeps sessions in a local file. No slot, so an update is a short interruption |
| PostgreSQL 17, B1ms, 32 GB | Private network only, TLS checked against its certificate, 14 days of backups |
| Storage account | File shares for uploads and sessions; reachable from the app's subnet only |
| Storage account for media | Public videos and subtitles, see [below](#public-media) |
| Key Vault | Passwords of the database and the administrator |
| Mail | Not on Azure: sent from `info@open-regels.nl`, on `mail.open-regels.nl` |
| Two identities | One reads the secrets for the app, one lets GitHub change the image of this app |

## First time

You need Owner on the subscription, `az` (signed in), `jq` and `dig`.

1. Merge to `main`. The workflow `Deploy` builds the image and skips the deployment.
2. Make the package `forum` public in the packages of the organisation on GitHub.
3. `deploy/azure/deploy.sh <e-mail address of the administrator>`. It shows what it will do and asks first.
4. Run it again once `dig community.open-regels.nl` answers. This adds the host name and certificate.
5. `deploy/azure/mail.sh`. This applies the theme and asks for the password of `info@open-regels.nl`.
6. On GitHub, limit the environment `production` to the branch `main`, and set the variables
   `AZURE_CLIENT_ID` (`deployClientId` in the output of step 3), `AZURE_TENANT_ID` and
   `AZURE_SUBSCRIPTION_ID`. Then run the workflow `Deploy` again, so that the app runs a fixed image.

## After that

- **New version:** every merge to `main` deploys. The workflow checks the signature of the image and
  waits until the new build answers. The bottom of every page shows which build that is.
- **Look, name, topics, rules:** run `mail.sh` and press Enter when it asks for the password. A
  deployment does not do this.
- **Infrastructure:** change the Bicep files and run `deploy.sh`.
- **New password for the mailbox:** run `mail.sh` again.

## Public media

`media.bicep` makes a storage account of its own for files that anyone may read. The container
`alef-videos` holds the ALEF how-to videos and their subtitles. Its address is `videoBaseUrl` in the
output of `deploy.sh`.

- **Reading:** anyone who knows the address of a file. The list of files is not public.
- **Uploading:** with your own Azure account (`az storage blob upload --auth-mode login`). Whoever runs
  `deploy.sh` gets the role for it; the account keys are switched off. A new role can take a few minutes
  to work.
- **Set at every upload,** because Azure has no default for them: the content type (`video/mp4` or
  `text/vtt`) and `Cache-Control: public, max-age=31536000, immutable`. Browsers therefore keep a file for
  a year: give a changed video a new name.
- **The ALEF videos:** `scripts/import-alef-videos.py <videoBaseUrl>` copies them from Pleio, prepares them
  and uploads what is missing. It never replaces a file. Its input is in the handoff, which is not in git.
- **Mistakes:** a deleted or overwritten file can be restored for 14 days.

**Cost,** excluding VAT, list prices of 29 December 2026: storing 1 GB is about €0.02 per month. Traffic is
free for the first 100 GB per month, which the whole subscription shares, and then about €0.08 per GB. A
video is 55 MB on average, so 1,000 full views are about 55 GB (free) and 5,000 about 275 GB (€14).

**Own domain:** not set up. An address such as `media.open-regels.nl` with HTTPS needs Azure Front Door:
about €32 per month, plus €0.155 per GB.

## While the forum is under construction

The notice at the top is in `theme/header.html`. `scripts/apply-theme.py` keeps search engines out.
Remove both at the launch.
