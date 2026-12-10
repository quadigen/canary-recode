import pathlib
import struct
import sys
import unittest
sys.path.insert(0,str(pathlib.Path(__file__).resolve().parents[1]/"tools"))
import porter

class ContentTests(unittest.TestCase):
    @staticmethod
    def rbxm_with_model_primary_part():
        def string(value):
            value = value.encode("utf-8")
            return struct.pack("<I", len(value)) + value

        def refs(values):
            encoded = []
            previous = 0
            for value in values:
                delta = value - previous
                previous = value
                zigzag = ((delta << 1) ^ (delta >> 31)) & 0xFFFFFFFF
                encoded.append(zigzag.to_bytes(4, "big"))
            return bytes(byte for column in zip(*encoded) for byte in column)

        def chunk(name, body):
            return name + struct.pack("<II", 0, len(body)) + bytes(4) + body

        model_inst = struct.pack("<I", 1) + string("Model") + bytes([0]) + struct.pack("<I", 1) + refs([10])
        part_inst = struct.pack("<I", 2) + string("Part") + bytes([0]) + struct.pack("<I", 1) + refs([20])
        primary_part = struct.pack("<I", 1) + string("PrimaryPart") + bytes([0x13]) + refs([20])
        parent = bytes([0]) + struct.pack("<I", 1) + refs([20]) + refs([10])
        header = b"<roblox!" + bytes.fromhex("89ff0d0a1a0a") + bytes(18)
        return header + b"".join((
            chunk(b"INST", model_inst),
            chunk(b"INST", part_inst),
            chunk(b"PROP", primary_part),
            chunk(b"PRNT", parent),
            chunk(b"END" + bytes([0]), b""),
        ))

    @staticmethod
    def rbxm_with_beam_attachments():
        def string(value):
            value = value.encode("utf-8")
            return struct.pack("<I", len(value)) + value

        def refs(values):
            encoded = []
            previous = 0
            for value in values:
                delta = value - previous
                previous = value
                zigzag = ((delta << 1) ^ (delta >> 31)) & 0xFFFFFFFF
                encoded.append(zigzag.to_bytes(4, "big"))
            return bytes(byte for column in zip(*encoded) for byte in column)

        def chunk(name, body):
            return name + struct.pack("<II", 0, len(body)) + bytes(4) + body

        model_inst = struct.pack("<I", 1) + string("Model") + bytes([0]) + struct.pack("<I", 1) + refs([10])
        part_inst = struct.pack("<I", 2) + string("Part") + bytes([0]) + struct.pack("<I", 1) + refs([20])
        attachment_inst = struct.pack("<I", 3) + string("Attachment") + bytes([0]) + struct.pack("<I", 2) + refs([30, 31])
        beam_inst = struct.pack("<I", 4) + string("Beam") + bytes([0]) + struct.pack("<I", 1) + refs([40])
        attachment0 = struct.pack("<I", 4) + string("Attachment0") + bytes([0x13]) + refs([30])
        attachment1 = struct.pack("<I", 4) + string("Attachment1") + bytes([0x13]) + refs([31])
        parent = bytes([0]) + struct.pack("<I", 4) + refs([20, 30, 31, 40]) + refs([10, 20, 20, 10])
        header = b"<roblox!" + bytes.fromhex("89ff0d0a1a0a") + bytes(18)
        return header + b"".join((
            chunk(b"INST", model_inst),
            chunk(b"INST", part_inst),
            chunk(b"INST", attachment_inst),
            chunk(b"INST", beam_inst),
            chunk(b"PROP", attachment0),
            chunk(b"PROP", attachment1),
            chunk(b"PRNT", parent),
            chunk(b"END" + bytes([0]), b""),
        ))

    def test_beam_class_and_attachment_references(self):
        self.assertIn("Beam", porter.DEFAULT_CLASSES)
        self.assertEqual(
            porter.CONTENT_URI_ALIASES["Beam"]["TextureContent"],
            "Texture",
        )
        self.assertIn("Beam", porter.REFERENCE_PROPERTIES)
        self.assertIn("Beam", porter.REFERENCE_PROPERTIES_REQUIRE_V8)
        self.assertEqual(porter.DEFAULT_ENUMS["TextureMode"], "TextureMode")
        self.assertEqual(
            porter.ENUM_REMAP["TextureMode"],
            {0: 0, 1: 1, 2: 2},
        )

        opts = porter.Options()
        model = porter.parse_rbxm(self.rbxm_with_beam_attachments(), opts)[0]
        beam = next(child for child in model.children if child.cls == "Beam")
        self.assertEqual(beam.props["Attachment0"], 30)
        self.assertEqual(beam.props["Attachment1"], 31)

        blob, count = porter.write_kine(model, opts)
        self.assertTrue(blob.startswith(porter.KINE_MAGIC))
        self.assertEqual(count, 5)

    def test_legacy_kine_drops_beam_attachment_references(self):
        opts = porter.Options()
        opts.kine_version = 7
        model = porter.parse_rbxm(self.rbxm_with_beam_attachments(), opts)[0]
        beam = next(child for child in model.children if child.cls == "Beam")
        self.assertFalse(porter.keep(beam, opts))
        _, count = porter.write_kine(model, opts)
        self.assertEqual(count, 4)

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

    def test_model_primary_part_reference(self):
        opts = porter.Options()
        roots = porter.parse_rbxm(self.rbxm_with_model_primary_part(), opts)
        self.assertEqual(len(roots), 1)
        model = roots[0]
        self.assertEqual(model.cls, "Model")
        self.assertEqual(model.props["PrimaryPart"], 20)
        self.assertEqual(model.children[0].cls, "Part")

        blob, count = porter.write_kine(model, opts)
        self.assertTrue(blob.startswith(porter.KINE_MAGIC))
        self.assertEqual(count, 2)

    def test_legacy_kine_keeps_model_without_primary_part_reference(self):
        opts = porter.Options()
        opts.kine_version = 7
        model = porter.parse_rbxm(self.rbxm_with_model_primary_part(), opts)[0]
        self.assertNotIn("PrimaryPart", model.props)
        self.assertTrue(porter.keep(model, opts))
        _, count = porter.write_kine(model, opts)
        self.assertEqual(count, 2)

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

    @staticmethod
    def rbxm_with_audio():
        def string(value):
            value = value.encode("utf-8")
            return struct.pack("<I", len(value)) + value

        def columns(words):
            encoded = [w.to_bytes(4, "big") for w in words]
            return bytes(byte for column in zip(*encoded) for byte in column)

        def refs(values):
            words, previous = [], 0
            for value in values:
                delta, previous = value - previous, value
                words.append(((delta << 1) ^ (delta >> 31)) & 0xFFFFFFFF)
            return columns(words)

        def floats(values):
            words = []
            for value in values:
                bits = struct.unpack("<I", struct.pack("<f", value))[0]
                words.append(((bits << 1) | (bits >> 31)) & 0xFFFFFFFF)
            return columns(words)

        def chunk(name, body):
            return name + struct.pack("<II", 0, len(body)) + bytes(4) + body

        def inst(class_id, name, ref):
            return struct.pack("<I", class_id) + string(name) + bytes([0]) + struct.pack("<I", 1) + refs([ref])

        def prop(class_id, name, kind, payload):
            return chunk(b"PROP", struct.pack("<I", class_id) + string(name) + bytes([kind]) + payload)

        header = b"<roblox!" + bytes.fromhex("89ff0d0a1a0a") + bytes(18)
        return header + b"".join((
            chunk(b"INST", inst(1, "Model", 10)),
            chunk(b"INST", inst(2, "SoundGroup", 20)),
            chunk(b"INST", inst(3, "Sound", 30)),
            chunk(b"INST", inst(4, "AudioPlayer", 40)),
            chunk(b"INST", inst(5, "AudioFader", 50)),
            chunk(b"INST", inst(6, "Wire", 60)),
            prop(3, "SoundGroup", 0x13, refs([20])),
            prop(3, "xmlRead_MaxDistance_3", 0x04, floats([250.0])),
            prop(3, "RollOffMode", 0x12, columns([2])),
            prop(3, "SoundId", 0x01, string("rbxassetid://111")),
            prop(4, "Asset", 0x01, string("rbxassetid://222")),
            prop(6, "SourceInstance", 0x13, refs([40])),
            prop(6, "TargetInstance", 0x13, refs([50])),
            chunk(b"PRNT", bytes([0]) + struct.pack("<I", 5) + refs([20, 30, 40, 50, 60]) + refs([10] * 5)),
            chunk(b"END" + bytes([0]), b""),
        ))

    def test_audio_classes_references_and_assets(self):
        for cls in ("SoundGroup", "ReverbSoundEffect", "Wire", "AudioPlayer", "AudioEmitter",
                    "AudioListener", "AudioDeviceOutput", "AudioAnalyzer", "AudioFilter"):
            self.assertIn(cls, porter.DEFAULT_CLASSES)

        opts = porter.Options()
        model = porter.parse_rbxm(self.rbxm_with_audio(), opts)[0]
        by_class = {child.cls: child for child in model.children}
        sound, player, wire = by_class["Sound"], by_class["AudioPlayer"], by_class["Wire"]
        self.assertEqual(sound.props["SoundGroup"], 20)
        self.assertEqual(wire.props["SourceInstance"], 40)
        self.assertEqual(wire.props["TargetInstance"], 50)
        self.assertEqual(sound.props["RollOffMaxDistance"], porter.enc_number(250.0))
        self.assertNotIn("xmlRead_MaxDistance_3", sound.props)
        self.assertEqual(sound.props["RollOffMode"], porter.enc_enum("RollOffMode", 2))

        self.assertEqual(
            [(key, asset, kind) for key, _, asset, kind in porter.iter_asset_properties(player, opts)],
            [("Asset", "222", porter.ASSET_AUDIO)],
        )
        self.assertEqual(
            [(key, asset, kind) for key, _, asset, kind in porter.iter_asset_properties(sound, opts)],
            [("SoundId", "111", porter.ASSET_AUDIO)],
        )
        other = porter.Inst("StringValue", 1)
        other.props["Asset"] = porter.enc_string(b"rbxassetid://333")
        self.assertEqual(list(porter.iter_asset_properties(other, opts)), [])

        _, count = porter.write_kine(model, opts)
        self.assertEqual(count, 6)

    def test_legacy_kine_keeps_sound_but_drops_wire(self):
        opts = porter.Options()
        opts.kine_version = 7
        model = porter.parse_rbxm(self.rbxm_with_audio(), opts)[0]
        sound = next(child for child in model.children if child.cls == "Sound")
        wire = next(child for child in model.children if child.cls == "Wire")
        self.assertNotIn("SoundGroup", sound.props)
        self.assertTrue(porter.keep(sound, opts))
        self.assertFalse(porter.keep(wire, opts))

    def test_script_audio_player_asset(self):
        inst = porter.Inst("Script", 100)
        source = 'local p = Instance.new("AudioPlayer")\np.Asset = "rbxassetid://4004"'
        inst.props["Source"] = porter.enc_string(source.encode("utf-8"))
        references = set(porter.iter_script_image_references(inst, porter.Options()))
        self.assertEqual(references, {("4004", porter.ASSET_AUDIO)})

    def test_builtin_icons_cover_porter_classes_and_services(self):
        icon_dir = pathlib.Path(__file__).resolve().parents[1] / "src/engine/assets/images/icons"
        available = {path.stem for path in icon_dir.glob("*.svg")}
        expected = set(porter.DEFAULT_CLASSES) | porter.MAP_CONTENT_SERVICES
        self.assertEqual(expected - available, set())
        opts = porter.Options()
        for service in porter.MAP_CONTENT_SERVICES:
            self.assertTrue(porter.keep(porter.Inst(service, -1, True), opts), service)

if __name__ == "__main__":
    unittest.main()
