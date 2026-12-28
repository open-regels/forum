#!/usr/bin/env bash
# Creates or updates the production environment. Shows the changes and asks first.
#
# Usage: deploy/azure/deploy.sh <e-mail address of the administrator>
#
# Safe to repeat: passwords are generated once and then read from the key vault,
# and the image that runs now is kept. The first run ends without the host name;
# run it again to add that, once the DNS records exist.
set -euo pipefail

subscription="Platform Regelbeheer 2025 - C1427"
group=rg-open-regels-forum-prod
app=open-regels-forum-prod
host=community.open-regels.nl
package=ghcr.io/open-regels/forum
bicep_version=v0.49.2

admin_email=${1:?Usage: $0 <e-mail address of the administrator>}
here=$(cd "$(dirname "$0")" && pwd)
az() { command az "$@" --subscription "$subscription"; }

command az account show --subscription "$subscription" --output none
command az bicep install --version "$bicep_version" --only-show-errors
operator=$(command az ad signed-in-user show --query id --output tsv)

vault=
if [ "$(az group exists --name "$group")" = true ]; then
  vault=$(az keyvault list --resource-group "$group" --query '[0].name' --output tsv)
fi
errors=$(mktemp)
parameters=$(mktemp)
trap 'rm -f "$parameters" "$errors"' EXIT
secret() { # name, value for the first time
  local value=
  if [ -n "$vault" ]; then
    # Missing is fine: the first run stopped halfway. Any other failure must stop the
    # script, because a new password would lock the forum out.
    if ! value=$(az keyvault secret show --vault-name "$vault" --name "$1" --query value \
      --output tsv 2> "$errors"); then
      grep -q SecretNotFound "$errors" || { cat "$errors" >&2; return 1; }
      value=
    fi
  fi
  echo "${value:-$2}"
}
database_password=$(secret database-password "$(openssl rand -hex 16)")
admin_password=$(secret admin-password "$(openssl rand -hex 16)")
smtp_password=$(secret smtp-password not-set-yet)

image=
if [ -n "$vault" ]; then
  image=$(az webapp config show --resource-group "$group" --name "$app" \
    --query linuxFxVersion --output tsv 2> /dev/null | sed 's/^DOCKER|//' || true)
fi
bind=false
[ -z "$(dig +short CNAME "$host")" ] || bind=true
echo "Host name $host: $bind (false on the first run)"

# In a file that only you can read, not on the command line.
jq -n --arg image "${image:-$package:latest}" --arg email "$admin_email" --arg operator "$operator" \
  --arg admin "$admin_password" --arg database "$database_password" --arg smtp "$smtp_password" \
  --argjson bind "$bind" '{
    "$schema": "https://schema.management.azure.com/schemas/2019-04-01/deploymentParameters.json#",
    contentVersion: "1.0.0.0",
    parameters: ({image: $image, adminEmail: $email, operatorObjectId: $operator, adminPassword: $admin,
      databasePassword: $database, smtpPassword: $smtp, bindHostName: $bind} | map_values({value: .}))
  }' > "$parameters"

az deployment sub create --name forum-prod --location westeurope \
  --template-file "$here/main.bicep" --parameters "@$parameters" --confirm-with-what-if \
  --query properties.outputs --output yamlc

echo "The password of the administrator is in the key vault, as admin-password."
