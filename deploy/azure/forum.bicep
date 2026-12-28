param location string
param tags object
param appName string
param hostName string
param mailDomain string
param image string
param adminEmail string
@secure()
param adminPassword string
@secure()
param databasePassword string
@secure()
param smtpPassword string
param operatorObjectId string

var suffix = uniqueString(resourceGroup().id)
var databaseServer = 'forum-pg-${suffix}'
var databaseName = 'answer'
var databaseUser = 'forumadmin'
var databaseZone = 'forum.private.postgres.database.azure.com'

// Built-in roles
var secretsUser = '4633458b-17de-408a-b874-0445c86b69e6'
var secretsOfficer = 'b86a8fe4-44ce-4948-aee5-eccb2c155cd7'
var websiteContributor = 'de139f84-1756-47ae-9be6-808fbbe84772'

// ── Network ──────────────────────────────────────────────────────────────────
resource network 'Microsoft.Network/virtualNetworks@2024-05-01' = {
  name: 'vnet-forum-prod'
  location: location
  tags: tags
  properties: {
    addressSpace: { addressPrefixes: ['10.60.0.0/24'] }
    subnets: [
      {
        name: 'app'
        properties: {
          addressPrefix: '10.60.0.0/27'
          delegations: [{ name: 'app', properties: { serviceName: 'Microsoft.Web/serverFarms' } }]
          serviceEndpoints: [{ service: 'Microsoft.Storage' }]
        }
      }
      {
        name: 'database'
        properties: {
          addressPrefix: '10.60.0.32/28'
          delegations: [{ name: 'database', properties: { serviceName: 'Microsoft.DBforPostgreSQL/flexibleServers' } }]
        }
      }
    ]
  }

  resource appSubnet 'subnets' existing = { name: 'app' }
  resource databaseSubnet 'subnets' existing = { name: 'database' }
}

resource privateZone 'Microsoft.Network/privateDnsZones@2024-06-01' = {
  name: databaseZone
  location: 'global'
  tags: tags

  resource link 'virtualNetworkLinks' = {
    name: 'forum'
    location: 'global'
    properties: {
      registrationEnabled: false
      virtualNetwork: { id: network.id }
    }
  }
}

// ── Database: reachable from the virtual network only ────────────────────────
resource postgres 'Microsoft.DBforPostgreSQL/flexibleServers@2024-08-01' = {
  name: databaseServer
  location: location
  tags: tags
  sku: { name: 'Standard_B1ms', tier: 'Burstable' }
  properties: {
    version: '17'
    administratorLogin: databaseUser
    administratorLoginPassword: databasePassword
    storage: { storageSizeGB: 32, autoGrow: 'Enabled' }
    backup: { backupRetentionDays: 14, geoRedundantBackup: 'Disabled' }
    highAvailability: { mode: 'Disabled' }
    network: {
      delegatedSubnetResourceId: network::databaseSubnet.id
      privateDnsZoneArmResourceId: privateZone.id
    }
  }
  dependsOn: [privateZone::link]

  resource database 'databases' = {
    name: databaseName
    properties: { charset: 'UTF8', collation: 'en_US.utf8' }
  }
}

// ── Files: uploads and login sessions ────────────────────────────────────────
resource storage 'Microsoft.Storage/storageAccounts@2024-01-01' = {
  name: 'forum${suffix}'
  location: location
  tags: tags
  kind: 'StorageV2'
  sku: { name: 'Standard_LRS' }
  properties: {
    minimumTlsVersion: 'TLS1_2'
    supportsHttpsTrafficOnly: true
    allowBlobPublicAccess: false
    // App Service mounts a file share with the account key; there is no other way.
    allowSharedKeyAccess: true
    networkAcls: {
      defaultAction: 'Deny'
      bypass: 'None'
      virtualNetworkRules: [{ id: network::appSubnet.id, action: 'Allow' }]
    }
  }

  resource files 'fileServices' = {
    name: 'default'
    properties: { shareDeleteRetentionPolicy: { enabled: true, days: 14 } }

    resource uploads 'shares' = { name: 'uploads', properties: { shareQuota: 50 } }
    resource cache 'shares' = { name: 'cache', properties: { shareQuota: 1 } }
  }
}

// ── Secrets ──────────────────────────────────────────────────────────────────
resource appIdentity 'Microsoft.ManagedIdentity/userAssignedIdentities@2023-01-31' = {
  name: 'id-forum-app-prod'
  location: location
  tags: tags
}

resource vault 'Microsoft.KeyVault/vaults@2023-07-01' = {
  name: 'forum-${suffix}'
  location: location
  tags: tags
  properties: {
    tenantId: subscription().tenantId
    sku: { family: 'A', name: 'standard' }
    enableRbacAuthorization: true
    enablePurgeProtection: true
    softDeleteRetentionInDays: 90
  }

  resource database 'secrets' = { name: 'database-password', properties: { value: databasePassword } }
  resource admin 'secrets' = { name: 'admin-password', properties: { value: adminPassword } }
  resource smtp 'secrets' = { name: 'smtp-password', properties: { value: smtpPassword } }
}

resource appReadsSecrets 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(vault.id, appIdentity.id, secretsUser)
  scope: vault
  properties: {
    principalId: appIdentity.properties.principalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', secretsUser)
  }
}

resource operatorManagesSecrets 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(vault.id, operatorObjectId, secretsOfficer)
  scope: vault
  properties: {
    principalId: operatorObjectId
    principalType: 'User'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', secretsOfficer)
  }
}

// ── App ──────────────────────────────────────────────────────────────────────
resource plan 'Microsoft.Web/serverfarms@2024-04-01' = {
  name: 'plan-forum-prod'
  location: location
  tags: tags
  kind: 'linux'
  sku: { name: 'B1', capacity: 1 } // one: Answer keeps sessions in a local file
  properties: { reserved: true }
}

resource app 'Microsoft.Web/sites@2024-04-01' = {
  name: appName
  location: location
  tags: tags
  kind: 'app,linux,container'
  identity: {
    type: 'UserAssigned'
    userAssignedIdentities: { '${appIdentity.id}': {} }
  }
  properties: {
    serverFarmId: plan.id
    httpsOnly: true
    clientAffinityEnabled: false
    keyVaultReferenceIdentity: appIdentity.id
    virtualNetworkSubnetId: network::appSubnet.id
    siteConfig: {
      linuxFxVersion: 'DOCKER|${image}'
      alwaysOn: true
      ftpsState: 'Disabled'
      minTlsVersion: '1.2'
      http20Enabled: true
      healthCheckPath: '/answer/api/v1/siteinfo'
    }
  }
  dependsOn: [appReadsSecrets]

  resource settings 'config' = {
    name: 'appsettings'
    properties: {
      WEBSITES_PORT: '8080'
      WEBSITES_ENABLE_APP_SERVICE_STORAGE: 'false'
      WEBSITES_CONTAINER_START_TIME_LIMIT: '600'
      TZ: 'Europe/Amsterdam'
      DB_HOST: postgres.properties.fullyQualifiedDomainName
      DB_NAME: databaseName
      DB_USERNAME: databaseUser
      DB_PASSWORD: '@Microsoft.KeyVault(VaultName=${vault.name};SecretName=${vault::database.name})'
      // Below here: only used while the database is empty.
      LANGUAGE: 'nl_NL'
      SITE_NAME: 'Community open-regels.nl'
      SITE_URL: 'https://${hostName}'
      CONTACT_EMAIL: adminEmail
      ADMIN_NAME: 'beheerder'
      ADMIN_EMAIL: adminEmail
      ADMIN_PASSWORD: '@Microsoft.KeyVault(VaultName=${vault.name};SecretName=${vault::admin.name})'
      EXTERNAL_CONTENT_DISPLAY: 'ask_before_display'
    }
    dependsOn: [mounts, postgres::database]
  }

  resource mounts 'config' = {
    name: 'azurestorageaccounts'
    properties: {
      uploads: {
        type: 'AzureFiles'
        accountName: storage.name
        shareName: storage::files::uploads.name
        mountPath: '/data/uploads'
        accessKey: storage.listKeys().keys[0].value
      }
      cache: {
        type: 'AzureFiles'
        accountName: storage.name
        shareName: storage::files::cache.name
        mountPath: '/data/cache'
        accessKey: storage.listKeys().keys[0].value
      }
    }
  }

  resource logs 'config' = {
    name: 'logs'
    properties: {
      httpLogs: { fileSystem: { enabled: true, retentionInDays: 7, retentionInMb: 35 } }
    }
  }

  resource noScmPassword 'basicPublishingCredentialsPolicies' = { name: 'scm', properties: { allow: false } }
  resource noFtpPassword 'basicPublishingCredentialsPolicies' = { name: 'ftp', properties: { allow: false } }
}

// ── Deployment from GitHub: may change this one app, nothing else ────────────
resource deployIdentity 'Microsoft.ManagedIdentity/userAssignedIdentities@2023-01-31' = {
  name: 'id-forum-deploy-prod'
  location: location
  tags: tags

  resource github 'federatedIdentityCredentials' = {
    name: 'github-production'
    properties: {
      issuer: 'https://token.actions.githubusercontent.com'
      subject: 'repo:open-regels/forum:environment:production'
      audiences: ['api://AzureADTokenExchange']
    }
  }
}

resource deployChangesApp 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(app.id, deployIdentity.id, websiteContributor)
  scope: app
  properties: {
    principalId: deployIdentity.properties.principalId
    principalType: 'ServicePrincipal'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', websiteContributor)
  }
}

// ── Mail. Verifying and linking the domain happens in mail.sh ────────────────
resource mail 'Microsoft.Communication/emailServices@2023-04-01' = {
  name: 'forum-mail-${suffix}'
  location: 'global'
  tags: tags
  properties: { dataLocation: 'Europe' }

  resource domain 'domains' = {
    name: mailDomain
    location: 'global'
    tags: tags
    properties: { domainManagement: 'CustomerManaged', userEngagementTracking: 'Disabled' }

    resource noreply 'senderUsernames' = {
      name: 'noreply'
      properties: { username: 'noreply', displayName: 'Community open-regels' }
    }
  }
}

output appHostName string = app.properties.defaultHostName
#disable-next-line outputs-should-not-contain-secrets // a public DNS value
output appVerificationId string = app.properties.customDomainVerificationId
output mailVerification string = mail::domain.properties.verificationRecords.Domain.value
output deployClientId string = deployIdentity.properties.clientId
output vaultName string = vault.name
output mailServiceName string = mail.name
output communicationName string = 'forum-acs-${suffix}'
