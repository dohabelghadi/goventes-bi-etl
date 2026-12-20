# Portfolio audit — GoVentes BI

## Evidence and source scope

The original archive contains the SSIS project, six SQL restore scripts in duplicate ZIP form, and three academic Word documents (report, SFD and STD). All three identify Doha Belghadi as the project author; no group authors were removed. The project owner confirmed permission to share the full training dataset. The full original Word reports are now included as sanitized academic reference copies under [reports](../reports), alongside the public Markdown summaries. Local workstation/account identifiers were anonymized in text and selected screenshot labels. The internal-use classification is retained; authorization to redistribute institutional material must be confirmed before public publication. The source documents remain unchanged.

The archive's SQL scripts have 500,441 rows over five tables. All natural keys are unique; one order detail refers to a product absent from the product table. Offline Decimal arithmetic matches the original Datamart revenue as reported (4,686,784,393.49). The live academic source total recorded later was 4,686,775,768.85 (difference 8,624.64), consistent with the report's diagnosis of updates since the snapshot. The offline profile is not the same as querying the later live database.

## Findings and responses

| Finding in archive | Portfolio action |
|---|---|
| The source restore is present, but no standalone STG/DWH/DM schema installer | Reconstructed schema and fresh-instance preflight |
| MERGE_branch matches inactive as well as current versions; several SCD tasks duplicate the same pattern | One consistent transaction-scoped update-close/insert-new pattern for all five tables |
| Fact load only inserted with NOT EXISTS; report documented stale sales totals | Current-state fact UPDATE/INSERT/DELETE and exact reconciliation |
| Original report's Unknown Product technically present but task did not route missing lookups | Fixed surrogate key -1 for all four dimensions; FKs non-null |
| Source query OpenRowset metadata showed branch even for other SQL-command-mode flows | Matched design-time OpenRowset labels to real source tables; name mappings verified |
| Project protection was EncryptSensitiveWithUserKey, with encrypted verifier and machine metadata | DontSaveSensitive, remove verifier, preserve integrated Windows auth, remove actual machine/account metadata |
| Original runtime required Visual Studio/SSIS | Preserve original project structure; add SQL-only runner using the same extraction/hash and task SQL |
| Date dimension set DATEFIRST before SET LANGUAGE (which can reset it) | Set language first, then Monday-first weekday numbering |
| No reusable deployment/operational scripts | Optional disabled Agent job and monitoring queries |
| No automated repository validation | Offline unit checks and CI workflow |

## Historical evidence versus new verification

Historical report records 446,024 facts, 0 duplicate lines, and 4 consecutive successful executions under 30 seconds. The screenshots in README are from that original successful run, **not** the revised package. The new offline tests validate schema contracts, XML and SQL synchronization, stage mappings by field name, absence of the local machine/verifier metadata, control flow, and the full source profile. There is no SQL Server, Windows SSIS runtime or Visual Studio installation in this validation environment, so live execution remains unverified. The project owner independently built the revised Visual Studio project on 20 December 2026: 1 succeeded, 0 errors, 0 warnings. The improved implementation has not been performance benchmarked.

## Operational limitations

The ETL uses a full source snapshot rather than CDC; source changes during extraction may produce inconsistent snapshots. Run only one writer at a time. The datamart is current-state (not a point-in-time historized star model); dimensions retain known members, and failed current source lookups map to -1. Source deletes remove live facts but do not erase warehouse history. The SQL Agent schedule is optional, disabled by default and intended for an isolated training environment. Local certificate trust in the archived connection strings is appropriate only for isolated development; use verified server certificates outside that setting.
