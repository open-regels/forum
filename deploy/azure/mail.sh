#!/usr/bin/env bash
# Applies the theme to production and lets the forum send mail from info@open-regels.nl.
# Run after deploy.sh, when the forum answers, and again when the password changes.
#
# Asks for the password of the mailbox. Answer keeps it in its database. Press Enter to
# apply the theme only and leave the mail settings as they are.
set -euo pipefail

subscription="Platform Regelbeheer 2025 - C1427"
group=rg-open-regels-forum-prod
app=open-regels-forum-prod
base=https://community.open-regels.nl
# The machine behind mail.open-regels.nl. Its certificate has this name, not that one.
FORUM_SMTP_HOST=srv12428.hostingserver.nl

FORUM_SMTP_USERNAME=info@open-regels.nl
FORUM_SMTP_FROM=$FORUM_SMTP_USERNAME
here=$(cd "$(dirname "$0")" && pwd)
az() { command az "$@" --subscription "$subscription" --only-show-errors; }

read -rsp "Password of $FORUM_SMTP_USERNAME (Enter to keep it): " FORUM_SMTP_PASSWORD
echo
[ -n "$FORUM_SMTP_PASSWORD" ] || FORUM_SMTP_HOST=

vault=$(az keyvault list --resource-group "$group" --query '[0].name' --output tsv)
FORUM_ADMIN_EMAIL=$(az webapp config appsettings list --resource-group "$group" --name "$app" \
  --query "[?name=='ADMIN_EMAIL'].value" --output tsv)
FORUM_ADMIN_PASSWORD=$(az keyvault secret show --vault-name "$vault" --name admin-password --query value --output tsv)

export FORUM_ADMIN_EMAIL FORUM_ADMIN_PASSWORD
export FORUM_SMTP_HOST FORUM_SMTP_USERNAME FORUM_SMTP_FROM FORUM_SMTP_PASSWORD
"$here/../../scripts/apply-theme.py" "$base"
