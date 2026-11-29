import pathlib
import struct
import sys
import unittest
sys.path.insert(0,str(pathlib.Path(__file__).resolve().parents[1]/"tools"))
import porter

class ContentTests(unittest.TestCase):
    def test_mixed_content(self):
        tags = (0,1,2,1)
        ints = [(v*2).to_bytes(4,"big") for v in tags]
        header = bytes(x for column in zip(*ints) for x in column)
        paths = [b"rbxassetid://123",b"file://face.png"]
        chunk = header + struct.pack("<I",len(paths))
        chunk += b"".join(struct.pack("<I",len(p))+p for p in paths)
        chunk += struct.pack("<I",1) + b"\0\0\0\x02" + struct.pack("<I",0)
        reader = porter.Buf(chunk)
        self.assertEqual(porter.decode_prop(0x22,reader,len(tags),None),
                         [None,("s",paths[0]),None,("s",paths[1])])
        self.assertEqual(reader.p,len(chunk))
    def test_sky_aliases(self):
        self.assertEqual(len(porter.CONTENT_URI_ALIASES["Sky"]),8)
        for property in porter.CONTENT_URI_ALIASES["Sky"].values():
            self.assertEqual(porter.ASSET_PROPERTY_KINDS[property],porter.ASSET_TEXTURE)

    def test_script_asset_table_audio_and_images(self):
        inst = porter.Inst("ModuleScript", 100)
        inst.name = "Assets"
        source = (
            'return { Icons = { Check = "rbxassetid://1001" }, '
            'Sounds = { Notification = "rbxassetid://2002" } }'
        )
        inst.props["Source"] = porter.enc_string(source.encode("utf-8"))
        opts = porter.Options()
        opts.embed_script_images = True
        references = set(porter.iter_script_image_references(inst, opts))
        self.assertEqual(references, {
            ("1001", porter.ASSET_TEXTURE),
            ("2002", porter.ASSET_AUDIO),
        })

    def test_indirect_logo_asset_source(self):
        source = (
            'UI.logo = "rbxassetid://3003"\n'
            'UI.syncedLogo = "rbxassetid://3004"\n'
            '-- UI.logo = "rbxassetid://9999"'
        )
        self.assertEqual(
            {asset for _, _, asset in porter.scan_luau_image_literals(source)},
            {"3003", "3004"},
        )

if __name__ == "__main__":
    unittest.main()
