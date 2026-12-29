// Public media: anyone may read a file whose address they know. Separate from the
// storage account in forum.bicep, which is private and holds uploads and sessions.
param location string
param tags object
param siteHostName string
param operatorObjectId string

// Built-in role
var blobContributor = 'ba92f5b4-2d11-453d-a403-e96b0029c9fe'

resource storage 'Microsoft.Storage/storageAccounts@2024-01-01' = {
  name: 'forummedia${uniqueString(resourceGroup().id)}'
  location: location
  tags: tags
  kind: 'StorageV2'
  sku: { name: 'Standard_LRS' }
  properties: {
    accessTier: 'Hot'
    minimumTlsVersion: 'TLS1_2'
    supportsHttpsTrafficOnly: true
    allowBlobPublicAccess: true // each container still has to choose it
    allowSharedKeyAccess: false // uploads sign in with Entra ID
  }

  resource blobs 'blobServices' = {
    name: 'default'
    properties: {
      // Without a version, anonymous requests get one from 2009 that does not send
      // Accept-Ranges, and then browsers cannot seek in a video.
      defaultServiceVersion: '2021-12-02'
      deleteRetentionPolicy: { enabled: true, days: 14 }
      cors: {
        corsRules: [
          {
            // <track> loads subtitles with CORS.
            allowedOrigins: ['https://${siteHostName}']
            allowedMethods: ['GET', 'HEAD']
            allowedHeaders: ['Range']
            exposedHeaders: []
            maxAgeInSeconds: 3600
          }
        ]
      }
    }

    resource alefVideos 'containers' = {
      name: 'alef-videos'
      properties: { publicAccess: 'Blob' } // files only, no listing
    }
  }
}

resource operatorUploads 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(storage::blobs::alefVideos.id, operatorObjectId, blobContributor)
  scope: storage::blobs::alefVideos
  properties: {
    principalId: operatorObjectId
    principalType: 'User'
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', blobContributor)
  }
}

output videoBaseUrl string = '${storage.properties.primaryEndpoints.blob}${storage::blobs::alefVideos.name}'
