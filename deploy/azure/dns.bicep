// Records for the forum only. The zone and its other records stay as they are.
param zoneName string
param hostLabel string
param appHostName string
param appVerificationId string

resource zone 'Microsoft.Network/dnsZones@2018-05-01' existing = {
  name: zoneName

  resource app 'CNAME' = {
    name: hostLabel
    properties: { TTL: 3600, CNAMERecord: { cname: appHostName } }
  }

  resource appVerification 'TXT' = {
    name: 'asuid.${hostLabel}'
    properties: { TTL: 3600, TXTRecords: [{ value: [appVerificationId] }] }
  }
}
