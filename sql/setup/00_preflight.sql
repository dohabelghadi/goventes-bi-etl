USE master;
GO
IF DB_ID(N'goventes') IS NOT NULL OR DB_ID(N'GoVentes_STG') IS NOT NULL
 OR DB_ID(N'GoVentes_DWH') IS NOT NULL OR DB_ID(N'GoVentes_DM') IS NOT NULL
 THROW 51000, 'One or more GoVentes databases already exist. Use a fresh isolated development instance; this installer will not overwrite them.', 1;
GO
