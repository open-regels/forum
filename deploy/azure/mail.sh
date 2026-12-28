#!/usr/bin/env bash
# Sets up outgoing mail: verifies the domain, creates the account that may send, and
# tells the forum about it. Run after deploy.sh, when the forum answers.
# Also run it to renew the password of that account, which expires after a year.
set -euo pipefail

subscription="Platform Regelbeheer 2025 - C1427"
group=rg-open-regels-forum-prod
domain=mail.community.open-regels.nl
base=https://community.open-regels.nl
entra_name=open-regels-forum-mail

here=$(cd "$(dirname "$0")" && pwd)
az() { command az "$@" --subscription "$subscription" --only-show-errors; }
command az config set extension.dynamic_install_allow_preview=true --only-show-errors

output() {
  az deployment sub show --name forum-prod --query "properties.outputs.$1.value" --output tsv
}
vault=$(output vaultName)
mail_service=$(output mailServiceName)
communication=$(output communicationName)

show_domain() {
  az communication email domain show --resource-group "$group" --email-service-name "$mail_service" \
    --domain-name "$domain" "$@"
}
for type in Domain SPF DKIM DKIM2; do
  for attempt in $(seq 20); do
    status=$(show_domain --query "verificationStates.$type.status" --output tsv)
    [ "$status" = Verified ] && break
    [ "$attempt" = 1 ] && az communication email domain initiate-verification --no-wait \
      --resource-group "$group" --email-service-name "$mail_service" --domain-name "$domain" \
      --verification-type "$type"
    sleep 15
  done
  [ "$status" = Verified ] || { echo "$type is not verified yet: $status. Try again later." >&2; exit 1; }
  echo "ok: $type"
done

az communication create --name "$communication" --resource-group "$group" --location global \
  --data-location Europe --linked-domains "$(show_domain --query id --output tsv)" --output none
communication_id=$(az communication show --name "$communication" --resource-group "$group" --query id --output tsv)
echo "ok: mail service"

client_id=$(command az ad app list --display-name "$entra_name" --query '[0].appId' --output tsv)
if [ -z "$client_id" ]; then
  client_id=$(command az ad app create --display-name "$entra_name" --query appId --output tsv)
  command az ad sp create --id "$client_id" --output none
  sleep 20 # Entra needs a moment before the account can get a role
fi
principal=$(command az ad sp show --id "$client_id" --query id --output tsv)
az role assignment create --assignee-object-id "$principal" --assignee-principal-type ServicePrincipal \
  --role "Communication and Email Service Owner" --scope "$communication_id" --output none
az communication smtp-username create --comm-service-name "$communication" --resource-group "$group" \
  --smtp-username forum --username "noreply@$domain" --entra-application-id "$client_id" \
  --tenant-id "$(command az account show --subscription "$subscription" --query tenantId --output tsv)" --output none
echo "ok: account that may send"

password=$(command az ad app credential reset --id "$client_id" --display-name forum --years 1 \
  --query password --output tsv --only-show-errors)
file=$(mktemp)
trap 'rm -f "$file"' EXIT
printf %s "$password" > "$file"
az keyvault secret set --vault-name "$vault" --name smtp-password --file "$file" --output none

FORUM_ADMIN_EMAIL=$(az webapp config appsettings list --resource-group "$group" --name open-regels-forum-prod \
  --query "[?name=='ADMIN_EMAIL'].value" --output tsv)
FORUM_ADMIN_PASSWORD=$(az keyvault secret show --vault-name "$vault" --name admin-password --query value --output tsv)
export FORUM_ADMIN_EMAIL FORUM_ADMIN_PASSWORD
FORUM_SMTP_HOST=smtp.azurecomm.net FORUM_SMTP_USERNAME="noreply@$domain" \
  FORUM_SMTP_FROM="noreply@$domain" FORUM_SMTP_PASSWORD="$password" "$here/../../scripts/apply-theme.py" "$base"
