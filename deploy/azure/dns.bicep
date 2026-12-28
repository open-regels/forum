// Records for the forum only. The zone and its other records stay as they are.
param zoneName string
param hostLabel string
param appHostName string
param appVerificationId string
param mailVerification string

var mailLabel = 'mail.${hostLabel}'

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

  resource mail 'TXT' = {
    name: mailLabel
    properties: {
      TTL: 3600
      TXTRecords: [
        { value: [mailVerification] }
        { value: ['v=spf1 include:spf.protection.outlook.com -all'] }
      ]
    }
  }

  resource dkim 'CNAME' = [
    for selector in ['selector1', 'selector2']: {
      name: '${selector}-azurecomm-prod-net._domainkey.${mailLabel}'
      properties: {
        TTL: 3600
        CNAMERecord: { cname: '${selector}-azurecomm-prod-net._domainkey.azurecomm.net' }
      }
    }
  ]

  resource dmarc 'TXT' = {
    name: '_dmarc.${mailLabel}'
    properties: { TTL: 3600, TXTRecords: [{ value: ['v=DMARC1; p=reject'] }] }
  }
}
