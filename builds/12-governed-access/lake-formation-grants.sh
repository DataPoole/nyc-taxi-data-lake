# Build 12: Lake Formation permissions (run after registering curated/riders and creating the data filter)
aws lakeformation revoke-permissions --principal DataLakePrincipalIdentifier=IAM_ALLOWED_PRINCIPALS \
  --resource '{"Table":{"DatabaseName":"dea_db","Name":"riders"}}' --permissions ALL --region us-east-1
aws lakeformation grant-permissions --principal DataLakePrincipalIdentifier=arn:aws:iam::124118675794:role/dea-analyst \
  --resource '{"DataCellsFilter":{"TableCatalogId":"124118675794","DatabaseName":"dea_db","TableName":"riders","Name":"riders_manhattan_no_contact"}}' \
  --permissions SELECT --region us-east-1
aws lakeformation grant-permissions --principal DataLakePrincipalIdentifier=arn:aws:iam::124118675794:role/dea-analyst \
  --resource '{"Table":{"DatabaseName":"dea_db","Name":"riders"}}' --permissions DESCRIBE --region us-east-1
