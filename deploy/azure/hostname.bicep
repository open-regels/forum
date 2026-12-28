// Three steps, in this order: name without a certificate, certificate, name with it.
param location string
param tags object
param appName string
param hostName string

resource app 'Microsoft.Web/sites@2024-04-01' existing = {
  name: appName
}

resource binding 'Microsoft.Web/sites/hostNameBindings@2024-04-01' = {
  parent: app
  name: hostName
  properties: { siteName: appName, hostNameType: 'Verified' }
}

resource certificate 'Microsoft.Web/certificates@2024-04-01' = {
  name: '${appName}-${hostName}'
  location: location
  tags: tags
  properties: {
    serverFarmId: resourceId('Microsoft.Web/serverfarms', 'plan-forum-prod')
    canonicalName: hostName
  }
  dependsOn: [binding]
}

module secure 'hostname-tls.bicep' = {
  name: 'forum-hostname-tls'
  params: {
    appName: appName
    hostName: hostName
    thumbprint: certificate.properties.thumbprint
  }
}
