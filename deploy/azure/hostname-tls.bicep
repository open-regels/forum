// A module of its own: one template cannot contain the same binding twice.
param appName string
param hostName string
param thumbprint string

resource binding 'Microsoft.Web/sites/hostNameBindings@2024-04-01' = {
  name: '${appName}/${hostName}'
  properties: { siteName: appName, hostNameType: 'Verified', sslState: 'SniEnabled', thumbprint: thumbprint }
}
