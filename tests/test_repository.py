"""Offline checks, not a replacement for executing the SSIS package on SQL Server."""
import json
import re
from pathlib import Path
import sys
import unittest
import xml.etree.ElementTree as ET
ROOT=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT/"scripts"))
from profile_source import profile, TABLES

DTS="{www.microsoft.com/SqlServer/Dts}"
SQL="{www.microsoft.com/sqlserver/dts/tasks/sqltask}"
SSIS="{www.microsoft.com/SqlServer/SSIS}"
PROJECT=ROOT/"ssis/GoVentes_BI/GoVentes_Staging_ETL"
TASK_FILES={"Execute SQL Task":"10_purge_staging.sql","SQL_Load_FactSales":"40_fact_sales.sql"}
TASK_FILES.update({"MERGE_"+t:"20_scd2_"+t+".sql" for t in TABLES})
TASK_FILES.update({"SQL_Load_Dim"+d:"30_dim_"+d.lower()+".sql" for d in ("Branch","Date","Product","RetailerContact")})

class RepositoryTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.package=ET.parse(PROJECT/"Package.dtsx")
        cls.project=ET.parse(PROJECT/"GoVentes_Staging_ETL.dtproj")
        cls.execs=cls.package.findall(".//"+DTS+"Executable")

    def test_package_sql_matches_reviewable_files(self):
        found={}
        for e in self.execs:
            for task in e.findall("./"+DTS+"ObjectData/"+SQL+"SqlTaskData"):
                found[e.get(DTS+"ObjectName")]=task.get(SQL+"SqlStatementSource")
        self.assertEqual(set(found),set(TASK_FILES))
        for task,filename in TASK_FILES.items():
            self.assertEqual(found[task].strip(),(ROOT/"sql/etl"/filename).read_text().strip())

    def test_success_control_flow(self):
        stages=["Purge_STG","Load_Staging","Load_DataWarehouse","Load_DM","SQL_Load_FactSales"]
        actual=[(x.get(DTS+"From"),x.get(DTS+"To")) for x in self.package.findall(".//"+DTS+"PrecedenceConstraint")]
        expected=[("Package\\"+a,"Package\\"+b) for a,b in zip(stages,stages[1:])]
        self.assertEqual(actual,expected)
        loops=[e for e in self.execs if e.get(DTS+"ExecutableType")=="STOCK:FOREACHLOOP"]
        self.assertEqual(len(loops),4)
        for loop in loops:
            self.assertEqual(len(loop.findall(".//FEIEItem")),1)

    def test_staging_column_mappings(self):
        stage_sql=(ROOT/"sql/etl/11_stage_snapshot.sql").read_text()
        destinations={}
        for component in self.package.findall(".//component"):
            if component.get("componentClassID")=="Microsoft.OLEDBDestination":
                table=component.find("./properties/property[@name='OpenRowset']").text.split(".")[-1].strip("[]")
                src=(ROOT/"data/training"/f"{table}.sql").read_text(encoding="utf-8-sig")
                schema=src.split("CREATE TABLE",1)[1].split(");",1)[0]
                names=re.findall(r"^\s*\[([^\]]+)\]\s+",schema,re.M)+["RowHash"]
                metadata=[e.get("name") for e in component.findall(".//externalMetadataColumn")]
                self.assertCountEqual(metadata,names)
                mappings={e.get("cachedName"): e.get("externalMetadataColumnId").rsplit("[",1)[-1].rstrip("]") for e in component.findall(".//inputColumn")}
                self.assertEqual(mappings,{n:n for n in names})
                destinations[table]=metadata
            if component.get("componentClassID")=="Microsoft.OLEDBSource":
                sql=component.find("./properties/property[@name='SqlCommand']").text.strip()
                self.assertIn("SHA2_256",sql)
                self.assertIn("INCLUDE_NULL_VALUES",sql)
                self.assertIn(sql,stage_sql)
        self.assertEqual(set(destinations),set(TABLES))

    def test_portable_nonsecret_configuration(self):
        self.assertEqual(self.package.getroot().get(DTS+"ProtectionLevel"),"0")
        proj=(PROJECT/"GoVentes_Staging_ETL.dtproj").read_text()
        self.assertIn("DontSaveSensitive",proj)
        self.assertNotIn("PasswordVerifier",proj)
        for file in PROJECT.glob("*"):
            if file.suffix in (".dtproj",".dtsx"):
                s=file.read_text()
                self.assertNotIn("DESKTOP-J4OIUVS",s)
                self.assertNotRegex(s,r"(?i)(?:password|pwd)\s*=\s*[^;\s\"<]+")
        managers=self.package.findall(".//"+DTS+"ConnectionManager")
        connection_strings=[e.get(DTS+"ConnectionString") for e in managers if e.get(DTS+"ConnectionString")]
        self.assertEqual(len(connection_strings),4)
        self.assertTrue(all("Integrated Security=SSPI" in c for c in connection_strings))

    def test_schema_constraints_and_unknown_members(self):
        ddl=(ROOT/"sql/setup/01_create_layers.sql").read_text()
        self.assertEqual(ddl.count("WHERE IsCurrent = 1"),5)
        dm=(ROOT/"sql/setup/02_create_datamart.sql").read_text()
        self.assertIn("ORDER_DETAIL_CODE INT NOT NULL UNIQUE",dm)
        self.assertEqual(dm.count("INT NOT NULL REFERENCES dbo.Dim"),4)
        self.assertEqual(dm.count("VALUES(-1"),4)

    def test_scd_and_fact_sql_contract(self):
        for t in TABLES:
            sql=(ROOT/"sql/etl"/f"20_scd2_{t}.sql").read_text()
            for token in ("BEGIN TRANSACTION","T.IsCurrent = 1","T.RowHash <> S.RowHash","S.RowHash, 1","ROLLBACK TRANSACTION"):
                self.assertIn(token,sql)
        fact=(ROOT/"sql/etl/40_fact_sales.sql").read_text()
        for token in ("UPDATE T","INSERT INTO GoVentes_DM.dbo.FactSales","DELETE T","COALESCE(P.sk_Product,-1)","EXCEPT SELECT"):
            self.assertIn(token,fact)

    def test_training_data_profile(self):
        actual=profile()
        reported=json.loads((ROOT/"docs/source-profile.json").read_text())
        self.assertEqual(actual,reported)
        self.assertEqual(actual["rows"],dict(zip(TABLES,[29,274,847,53267,446024])))
        self.assertEqual(actual["revenue"],"4686784393.49")
        self.assertEqual(actual["margin"],"1924839620.60")
        self.assertEqual(actual["orphan_lookups_by_order_line"]["product"],1)

if __name__=="__main__":
    unittest.main()
