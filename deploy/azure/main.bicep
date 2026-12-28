// The production environment of the forum. Run it with deploy/azure/deploy.sh.
targetScope = 'subscription'

param location string = 'westeurope'
param resourceGroupName string = 'rg-open-regels-forum-prod'
param appName string = 'open-regels-forum-prod'

@description('The existing DNS zone, in the same subscription.')
param dnsZoneName string = 'open-regels.nl'
param dnsResourceGroupName string = 'RG_PlatformRegelbeheer2025'
param hostLabel string = 'community'

@description('Image that runs now, or the first one. Later images come from the deployment workflow.')
param image string

param adminEmail string
@secure()
param adminPassword string
@secure()
param databasePassword string
@secure()
param smtpPassword string

@description('Object ID of the person who runs this: may read and write the secrets.')
param operatorObjectId string

@description('False on the first run: Azure can only bind the host name once its DNS records exist.')
param bindHostName bool

var tags = {
  project: 'open-regels-forum'
  environment: 'production'
  repository: 'open-regels/forum'
}

resource group 'Microsoft.Resources/resourceGroups@2024-03-01' = {
  name: resourceGroupName
  location: location
  tags: tags
}

module forum 'forum.bicep' = {
  name: 'forum'
  scope: group
  params: {
    location: location
    tags: tags
    appName: appName
    hostName: '${hostLabel}.${dnsZoneName}'
    mailDomain: 'mail.${hostLabel}.${dnsZoneName}'
    image: image
    adminEmail: adminEmail
    adminPassword: adminPassword
    databasePassword: databasePassword
    smtpPassword: smtpPassword
    operatorObjectId: operatorObjectId
  }
}

module dns 'dns.bicep' = {
  name: 'forum-dns'
  scope: resourceGroup(dnsResourceGroupName)
  params: {
    zoneName: dnsZoneName
    hostLabel: hostLabel
    appHostName: forum.outputs.appHostName
    appVerificationId: forum.outputs.appVerificationId
    mailVerification: forum.outputs.mailVerification
  }
}

module hostName 'hostname.bicep' = if (bindHostName) {
  name: 'forum-hostname'
  scope: group
  params: {
    location: location
    tags: tags
    appName: appName
    hostName: '${hostLabel}.${dnsZoneName}'
  }
  dependsOn: [dns]
}

output deployClientId string = forum.outputs.deployClientId
output vaultName string = forum.outputs.vaultName
output mailServiceName string = forum.outputs.mailServiceName
output communicationName string = forum.outputs.communicationName
