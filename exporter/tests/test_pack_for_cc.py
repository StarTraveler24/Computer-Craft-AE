import json, tempfile, unittest, sys
from pathlib import Path
sys.path.insert(0,str(Path(__file__).resolve().parents[1]/"tools"))
from pack_for_cc import process
class PackTest(unittest.TestCase):
    def test_filter_and_paging(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp); src=root/"export.json"
            records=[{"id":f"create:recipe{i}","source":"server_synced","type":"create:mixing","detail":"x"*90} for i in range(12)]
            records.append({"id":"create:oversized","detail":"x"*500})
            records.append({"id":"other:ignored"})
            src.write_text(json.dumps({"schema_version":1,"complete":True,"server_synced":records,"jei":[]}))
            m=process(src,root/"pages",["create:"],[],256,"server_synced")
            self.assertEqual(m["record_count"],12)
            self.assertEqual(m["oversized_count"],1)
            actual=[]
            for page in m["pages"]:
                data=(root/"pages"/page["file"]).read_bytes()
                self.assertLessEqual(len(data),256)
                actual+=json.loads(data)
            self.assertEqual(actual,records[:12])
    def test_refuses_partial(self):
        with tempfile.TemporaryDirectory() as tmp:
            root=Path(tmp); s=root/"export.json"; s.write_text('{"schema_version":1,"complete":false}')
            with self.assertRaises(ValueError): process(s,root/"out",[],[],256,"both")
if __name__=="__main__": unittest.main()
