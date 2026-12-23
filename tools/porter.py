#!/usr/bin/env python3
import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
import json
import math
import re
import urllib.error
import urllib.parse
import urllib.request
import xml.etree.ElementTree as ET
import threading
import os
import random
from pathlib import Path
import shutil
import struct
import subprocess
import sys
import time
import zlib
                                                                             
                                             
                                                                             
KINE_MAGIC = b"KINE"

                                                                           
                                                                               
ASSET_MESH, ASSET_TEXTURE, ASSET_AUDIO, ASSET_DATA = 1, 2, 3, 4
MAX_ASSET_BYTES = 32 * 1024 * 1024
MAX_ASSET_TOTAL_BYTES = 512 * 1024 * 1024
MAX_ASSET_COUNT = 8192
RBX_ASSET_ID = re.compile(r"^(?:rbxassetid://|https?://(?:www\.)?roblox\.com/asset/\?id=)([0-9]+)(?:[&#?].*)?$", re.I)
ASSET_PROPERTY_KINDS = {
    "MeshId": ASSET_MESH,
    "MeshContent": ASSET_MESH,
    "TextureId": ASSET_TEXTURE,
    "SkyboxRt": ASSET_TEXTURE,
    "SkyboxLf": ASSET_TEXTURE,
    "SkyboxUp": ASSET_TEXTURE,
    "SkyboxDn": ASSET_TEXTURE,
    "SkyboxBk": ASSET_TEXTURE,
    "SkyboxFt": ASSET_TEXTURE,
    "SunTextureId": ASSET_TEXTURE,
    "MoonTextureId": ASSET_TEXTURE,

    "Texture": ASSET_TEXTURE,
    "Image": ASSET_TEXTURE,
    "SoundId": ASSET_AUDIO,
    "ColorMap": ASSET_TEXTURE,
    "AlbedoMap": ASSET_TEXTURE,
    "NormalMap": ASSET_TEXTURE,
    "RoughnessMap": ASSET_TEXTURE,
    "MetalnessMap": ASSET_TEXTURE,
    "HeightMap": ASSET_TEXTURE,
    "AOMap": ASSET_TEXTURE,
    "AmbientOcclusionMap": ASSET_TEXTURE,
    "EmissiveMap": ASSET_TEXTURE,
    "EmissiveMask": ASSET_TEXTURE,
    "EmissiveMaskContent": ASSET_TEXTURE,
}

CLASS_ASSET_PROPERTY_KINDS = {
    "AudioPlayer": {"Asset": ASSET_AUDIO},
}


def asset_property_kind(cls, key):
    kind = CLASS_ASSET_PROPERTY_KINDS.get(cls, {}).get(key)
    return kind if kind is not None else ASSET_PROPERTY_KINDS.get(key)


TAG_NIL, TAG_BOOL, TAG_NUMBER, TAG_INTEGER, TAG_STRING, TAG_VECTOR3, TAG_USERDATA, TAG_ENUM = range(8)
TAG_INSTANCE_REF = 19
DT_AXES, DT_BRICKCOLOR, DT_CFRAME, DT_COLOR3, DT_COLORSEQUENCE = 0, 1, 2, 3, 4
DT_FACES, DT_FONT, DT_NUMBERRANGE, DT_NUMBERSEQUENCE = 7, 8, 9, 10
DT_PHYSICALPROPERTIES = 12
DT_UDIM, DT_UDIM2, DT_VECTOR2, DT_VECTOR3INT16 = 18, 19, 21, 24
                                                                             
                
                                                                             
def var_u32(v):
    out = bytearray()
    while v >= 0x80:
        out.append((v & 0x7F) | 0x80)
        v >>= 7
    out.append(v)
    return bytes(out)
def kstr(b):
    if isinstance(b, str):
        b = b.encode("utf-8")
    return var_u32(len(b)) + b
def enc_nil():
    return bytes([TAG_NIL])
def enc_bool(v):
    return bytes([TAG_BOOL, 1 if v else 0])
def enc_number(v):
    return bytes([TAG_NUMBER]) + struct.pack("<d", v)
def enc_integer(v):
    return bytes([TAG_INTEGER]) + struct.pack("<q", v)
def enc_string(b):
    return bytes([TAG_STRING]) + kstr(b)
def enc_vector3(x, y, z):
    return bytes([TAG_VECTOR3]) + struct.pack("<3f", x, y, z)
def enc_enum(name, value):
    return bytes([TAG_ENUM]) + kstr(name) + struct.pack("<q", value)
def enc_ud(dt_id, payload):
    return bytes([TAG_USERDATA]) + struct.pack("<H", dt_id) + payload
                                                                             
                                
                                                                             
def lz4_block_decompress(src, expected):
    out = bytearray()
    i, n = 0, len(src)
    while i < n:
        token = src[i]
        i += 1
        lit = token >> 4
        if lit == 15:
            while True:
                b = src[i]
                i += 1
                lit += b
                if b != 255:
                    break
        out += src[i:i + lit]
        i += lit
        if i >= n:
            break
        offset = src[i] | (src[i + 1] << 8)
        i += 2
        mlen = token & 15
        if mlen == 15:
            while True:
                b = src[i]
                i += 1
                mlen += b
                if b != 255:
                    break
        mlen += 4
        start = len(out) - offset
        if offset <= 0 or start < 0:
            raise ValueError("bad LZ4 offset")
        if offset >= mlen:
            out += out[start:start + mlen]
        else:
            for j in range(mlen):
                out.append(out[start + j])
    if len(out) != expected:
        raise ValueError("LZ4 size mismatch (%d != %d)" % (len(out), expected))
    return bytes(out)
def decompress(data, expected):
    if data[:4] == b"\x28\xb5\x2f\xfd":
        try:
            import zstandard
        except ImportError:
            raise SystemExit("This file uses zstd chunks: pip install zstandard")
        return zstandard.ZstdDecompressor().decompress(data, max_output_size=expected)
    return lz4_block_decompress(data, expected)
                                                                             
                    
                                                                             
class Buf:
    def __init__(self, data):
        self.d = data
        self.p = 0
    def take(self, n):
        if n < 0 or self.p + n > len(self.d):
            raise ValueError("unexpected end of chunk")
        r = self.d[self.p:self.p + n]
        self.p += n
        return r
    def u8(self):
        return self.take(1)[0]
    def u32(self):
        return struct.unpack("<I", self.take(4))[0]
    def string(self):
        return self.take(self.u32())
    def _columns(self, n, size):
        raw = self.take(n * size)
        cols = [raw[k * n:(k + 1) * n] for k in range(size)]
        return [int.from_bytes(bytes(t), "big") for t in zip(*cols)] if n else []
    def raw_u32s(self, n):
        return self._columns(n, 4)
    def ints(self, n):                  
        return [(v >> 1) ^ -(v & 1) for v in self._columns(n, 4)]
    def ints64(self, n):
        return [(v >> 1) ^ -(v & 1) for v in self._columns(n, 8)]
    def floats(self, n):
        out = []
        for v in self._columns(n, 4):
            bits = (v >> 1) | ((v & 1) << 31)
            out.append(struct.unpack("<f", struct.pack("<I", bits))[0])
        return out
    def refs(self, n):
        out, acc = [], 0
        for v in self.ints(n):
            acc += v
            out.append(acc)
        return out
    def le_floats(self, n):
        return list(struct.unpack("<%df" % n, self.take(4 * n)))
                                                                             
ROTATIONS = {
    0x02: (1, 0, 0, 0, 1, 0, 0, 0, 1), 0x03: (1, 0, 0, 0, 0, -1, 0, 1, 0),
    0x05: (1, 0, 0, 0, -1, 0, 0, 0, -1), 0x06: (1, 0, 0, 0, 0, 1, 0, -1, 0),
    0x07: (0, 1, 0, 1, 0, 0, 0, 0, -1), 0x09: (0, 0, 1, 1, 0, 0, 0, 1, 0),
    0x0A: (0, -1, 0, 1, 0, 0, 0, 0, 1), 0x0C: (0, 0, -1, 1, 0, 0, 0, -1, 0),
    0x0D: (0, 1, 0, 0, 0, 1, 1, 0, 0), 0x0E: (0, 0, -1, 0, 1, 0, 1, 0, 0),
    0x10: (0, -1, 0, 0, 0, -1, 1, 0, 0), 0x11: (0, 0, 1, 0, -1, 0, 1, 0, 0),
    0x14: (-1, 0, 0, 0, 1, 0, 0, 0, -1), 0x15: (-1, 0, 0, 0, 0, 1, 0, 1, 0),
    0x17: (-1, 0, 0, 0, -1, 0, 0, 0, 1), 0x18: (-1, 0, 0, 0, 0, -1, 0, -1, 0),
    0x19: (0, 1, 0, -1, 0, 0, 0, 0, 1), 0x1B: (0, 0, -1, -1, 0, 0, 0, 1, 0),
    0x1C: (0, -1, 0, -1, 0, 0, 0, 0, -1), 0x1E: (0, 0, 1, -1, 0, 0, 0, -1, 0),
    0x1F: (0, 1, 0, 0, 0, -1, -1, 0, 0), 0x20: (0, 0, 1, 0, 1, 0, -1, 0, 0),
    0x22: (0, -1, 0, 0, 0, 1, -1, 0, 0), 0x23: (0, 0, -1, 0, -1, 0, -1, 0, 0),
}
                                                            
DEFAULT_ENUMS = {
    "Shape": "PartType", "Material": "Material", "FormFactor": "FormFactor",
    "TopSurface": "SurfaceType", "BottomSurface": "SurfaceType",
    "LeftSurface": "SurfaceType", "RightSurface": "SurfaceType",
    "FrontSurface": "SurfaceType", "BackSurface": "SurfaceType",
    "Face": "NormalId", "TextXAlignment": "TextXAlignment",
    "TextYAlignment": "TextYAlignment", "SizeConstraint": "SizeConstraint",
    "SortOrder": "SortOrder", "FillDirection": "FillDirection",
    "HorizontalAlignment": "HorizontalAlignment",
    "VerticalAlignment": "VerticalAlignment", "ScaleType": "ScaleType",
    "ResamplerMode": "ResamplerMode", "CollisionFidelity": "CollisionFidelity",
    "AspectType": "AspectType", "DominantAxis": "DominantAxis",
    "RenderFidelity": "RenderFidelity", "ZIndexBehavior": "ZIndexBehavior",
    "AutomaticSize": "AutomaticSize", "BorderMode": "BorderMode",
    "ApplyStrokeMode": "ApplyStrokeMode", "LineJoinMode": "LineJoinMode",
    "CameraType": "CameraType", "Technology": "Technology", "RunContext": "RunContext",
    "TextureMode": "TextureMode",
    "TextTruncate": "TextTruncate", "RigType": "RigType",
    "DisplayDistanceType": "HumanoidDisplayDistanceType",
    "HealthDisplayType": "HumanoidHealthDisplayType", "NameOcclusion": "NameOcclusion",
    "RollOffMode": "RollOffMode", "HorizontalFlex": "UIFlexAlignment",
    "VerticalFlex": "UIFlexAlignment", "ItemLineAlignment": "ItemLineAlignment",
    "StartCorner": "StartCorner", "ScrollingDirection": "ScrollingDirection",
    "VerticalScrollBarPosition": "VerticalScrollBarPosition",
    "HorizontalScrollBarInset": "ScrollBarInset", "VerticalScrollBarInset": "ScrollBarInset",
    "ElasticBehavior": "ElasticBehavior", "AutomaticCanvasSize": "AutomaticSize",
    "SelectionBehaviorUp": "SelectionBehavior", "SelectionBehaviorDown": "SelectionBehavior",
    "SelectionBehaviorLeft": "SelectionBehavior", "SelectionBehaviorRight": "SelectionBehavior",
    "ResampleMode": "ResamplerMode", "FieldOfViewMode": "FieldOfViewMode",
    "ScreenInsets": "ScreenInsets", "SafeAreaCompatibility": "SafeAreaCompatibility",
    "TextInputType": "TextInputType", "Axis": "Axis",
    "EasingStyle": "EasingStyle", "EasingDirection": "EasingDirection",
    "HingeConstraint.ActuatorType": "ActuatorType",
    "Part.Font": "Font", "TextLabel.Font": "Font", "TextButton.Font": "Font",
    "TextBox.Font": "Font",
    "AudioFilter.FilterType": "AudioFilterType", "AudioAnalyzer.WindowSize": "AudioWindowSize",
    "AudioEmitter.SimulationFidelity": "AudioSimulationFidelity",
    "AudioListener.SimulationFidelity": "AudioSimulationFidelity",
    "AudioDeviceInput.AccessType": "AccessModifierType",
    "SoundService.AmbientReverb": "ReverbType",
    "ParticleEmitter.Shape": "ParticleEmitterShape",
    "ParticleEmitter.ShapeInOut": "ParticleEmitterShapeInOut",
    "ParticleEmitter.ShapeStyle": "ParticleEmitterShapeStyle",
    "ParticleEmitter.Orientation": "ParticleOrientation",
    "ParticleEmitter.EmissionDirection": "NormalId",
    "ParticleEmitter.FlipbookLayout": "ParticleFlipbookLayout",
    "ParticleEmitter.FlipbookMode": "ParticleFlipbookMode",
    "TextDirection": "TextDirection",
    "SurfaceGui.SizingMode": "SurfaceGuiSizingMode",
    "Frame.Style": "FrameStyle",
}
PROP_RENAMES = {"size": "Size", "Color3uint8": "Color",
                "xmlRead_MaxDistance_3": "RollOffMaxDistance",
                "xmlRead_MinDistance_3": "RollOffMinDistance"}
                                                                         
                                                                           
CONTENT_URI_ALIASES = {
    "Sky": {"SkyboxRightContent":"SkyboxRt", "SkyboxLeftContent":"SkyboxLf",
            "SkyboxUpContent":"SkyboxUp", "SkyboxDownContent":"SkyboxDn",
            "SkyboxBackContent":"SkyboxBk", "SkyboxFrontContent":"SkyboxFt",
            "MoonTextureContent":"MoonTextureId", "SunTextureContent":"SunTextureId"},
    "MeshPart": {"MeshContent":"MeshId", "TextureContent":"TextureId"},
    "SpecialMesh": {"MeshContent":"MeshId", "TextureContent":"TextureId"},
    "ImageLabel": {"ImageContent":"Image"}, "ImageButton": {"ImageContent":"Image"},
    "ParticleEmitter": {"TextureContent":"Texture"},
    "Beam": {"TextureContent":"Texture"}, "Trail": {"TextureContent":"Texture"},
    "Decal": {"TextureContent":"Texture"}, "Texture": {"TextureContent":"Texture"},
    "Sound": {"SoundContent":"SoundId", "AudioContent":"SoundId"}, "AudioPlayer": {"AudioContent":"Asset"},
    "MaterialVariant": {"ColorMapContent":"ColorMap", "NormalMapContent":"NormalMap",
                        "RoughnessMapContent":"RoughnessMap", "MetalnessMapContent":"MetalnessMap"},
    "SurfaceAppearance": {"ColorMapContent":"ColorMap", "NormalMapContent":"NormalMap",
                          "RoughnessMapContent":"RoughnessMap", "MetalnessMapContent":"MetalnessMap",
                          "EmissiveMaskContent":"EmissiveMask"},
}

REFERENCE_PROPERTIES = {
    "Model": {"PrimaryPart": "PrimaryPart"},
    **{cls: {"Attachment0": "Attachment0", "Attachment1": "Attachment1"}
       for cls in ("BallSocketConstraint", "HingeConstraint", "PrismaticConstraint",
                   "RodConstraint", "RopeConstraint", "SpringConstraint", "PlaneConstraint", "UniversalConstraint", "CylindricalConstraint", "LinearVelocity", "AlignOrientation", "Beam", "Trail")},
    "BillboardGui": {"Adornee": "Adornee", "PlayerToHideFrom": "PlayerToHideFrom"},
    "NoCollisionConstraint": {"Part0Internal": "Part0", "Part1Internal": "Part1", "Part0": "Part0", "Part1": "Part1"},
    "WeldConstraint": {"Part0Internal": "Part0", "Part1Internal": "Part1",
                       "Part0": "Part0", "Part1": "Part1"},
    **{cls: {"Part0Internal": "Part0", "Part1Internal": "Part1", "Part0": "Part0", "Part1": "Part1"}
       for cls in ("Weld", "Motor6D")},
    "Wire": {"SourceInstance": "SourceInstance", "TargetInstance": "TargetInstance"},
    "Sound": {"SoundGroup": "SoundGroup"},
}
                                                                         
                                                                         
                                                         
REFERENCE_PROPERTIES_REQUIRE_V8 = set(REFERENCE_PROPERTIES) - {"Model", "Sound"}
PRIMITIVE_SHAPES = {"WedgePart": 3, "CornerWedgePart": 4, "TrussPart": 7}
                                                                             
                                                                       
ROBLOX_ENUMS = {
    "TextureMode": {"Stretch": 0, "Wrap": 1, "Static": 2},
    "Material": {
        "Plastic": 256, "SmoothPlastic": 272, "Neon": 288, "Wood": 512, "WoodPlanks": 528,
        "Marble": 784, "Basalt": 788, "Slate": 800, "CrackedLava": 804, "Concrete": 816,
        "Limestone": 820, "Granite": 832, "Pavement": 836, "Brick": 848, "Pebble": 864,
        "Cobblestone": 880, "Rock": 896, "Sandstone": 912, "CorrodedMetal": 1040,
        "DiamondPlate": 1056, "Foil": 1072, "Metal": 1088, "Grass": 1280, "LeafyGrass": 1284,
        "Sand": 1296, "Fabric": 1312, "Snow": 1328, "Mud": 1344, "Ground": 1360,
        "Asphalt": 1376, "Salt": 1392, "Ice": 1536, "Glacier": 1552, "Glass": 1568,
        "ForceField": 1584, "Air": 1792, "Water": 2048,
    },
}
ENUM_REMAP = {}                                               
def build_enum_remap(kine_values):
    """kine_values: {"Enum": {"Item": value}}; optional "_roblox" key adds Roblox tables."""
    kine_values = dict(kine_values)
    ROBLOX_ENUMS.update(kine_values.pop("_roblox", {}))
    for enum, kmap in kine_values.items():
        rmap = ROBLOX_ENUMS.get(enum)
        if rmap is None:
            print("warning: no Roblox value table for enum %s; add one under \"_roblox\"" % enum, file=sys.stderr)
            continue
        ENUM_REMAP[enum] = {rv: kmap[name] for name, rv in rmap.items() if name in kmap}
                                                                                    
ROBLOX_ENUMS.update({
    "VerticalAlignment": {"Center": 0, "Top": 1, "Bottom": 2},
    "ApplyStrokeMode": {"Contextual": 1, "Border": 2},
    "CameraType": {"Fixed": 0, "Watch": 1, "Attach": 2, "Track": 3, "Follow": 4,
                   "Custom": 5, "Scriptable": 6, "Orbital": 7},
    "RigType": {"R6": 0, "R15": 1},
})
KINE_ENUMS = {                                            
    "Material": {"SmoothPlastic": 0, "Wood": 1, "Brick": 2, "Grass": 3, "Concrete": 4,
                 "Slate": 5, "Glass": 6, "Neon": 7, "Sand": 8, "Water": 9, "debug": 10, "Air": 11},
    "VerticalAlignment": {"Top": 0, "Center": 1, "Bottom": 2},
    "ApplyStrokeMode": {"Contextual": 0, "Border": 1},
    "CameraType": {"Custom": 0, "Scriptable": 1, "Orbital": 2, "FirstPerson": 3,
                   "ThirdPerson": 4, "Follow": 5, "Shoulder": 8, "TopDown": 9, "Isometric": 10},
    "RigType": {"R15": 0},
}
                                                                               
                                                              
ENUM_ITEM_ALIASES = {
    "Material": {
        "Plastic": "SmoothPlastic", "WoodPlanks": "Wood", "Marble": "Slate", "Basalt": "Slate",
        "CrackedLava": "Slate", "Limestone": "Concrete", "Granite": "Slate", "Pavement": "Concrete",
        "Pebble": "Concrete", "Cobblestone": "Brick", "Rock": "Slate", "Sandstone": "Sand",
        "CorrodedMetal": "SmoothPlastic", "DiamondPlate": "SmoothPlastic", "Foil": "SmoothPlastic",
        "Metal": "SmoothPlastic", "LeafyGrass": "Grass", "Fabric": "SmoothPlastic",
        "Snow": "SmoothPlastic", "Mud": "Sand", "Ground": "Grass", "Asphalt": "Concrete",
        "Salt": "Sand", "Ice": "Glass", "Glacier": "Glass", "ForceField": "Neon",
    },
}
def init_default_remaps():
    for enum, kmap in KINE_ENUMS.items():
        aliases = ENUM_ITEM_ALIASES.get(enum, {})
        remap = {}
        for rname, rvalue in ROBLOX_ENUMS[enum].items():
            kname = aliases.get(rname, rname)
            if kname in kmap:
                remap[rvalue] = kmap[kname]
        ENUM_REMAP[enum] = remap
init_default_remaps()

                                                                            
                                                                          
SCHEMA_PATH = Path(__file__).with_name("roblox_porter_schema.json")
ENGINE_ENUM_PATH = Path(__file__).resolve().parents[1] / "src/engine/enum/enum.odin"
ROBLOX_SCHEMA = json.loads(SCHEMA_PATH.read_text()) if SCHEMA_PATH.exists() else {}
def load_engine_enums():
    if not ENGINE_ENUM_PATH.exists():
        return {}
    result = {}
    for name, body in re.findall(r"(?m)^([A-Za-z_]\w*)\s*::\s*enum(?:\s+\w+)?\s*\{([^{}]*)\}", ENGINE_ENUM_PATH.read_text()):
        items = {}
        value = -1
        for line in re.sub(r"//[^\n]*", "", body).split(","):
            line = line.strip()
            if not line:
                continue
            match = re.fullmatch(r"([A-Za-z_]\w*)(?:\s*=\s*(-?(?:0[xX][0-9a-fA-F]+|[0-9_]+)))?", line)
            if not match:
                items = {}
                break
            item, raw = match.groups()
            value = int(raw.replace("_",""), 0) if raw is not None else value + 1
            items[item] = value
        if items:
            result[name] = items
    return result

ENGINE_ENUMS = load_engine_enums()
ROBLOX_ENUMS.update(ROBLOX_SCHEMA.get("enums", {}))
for enum, roblox_items in ROBLOX_ENUMS.items():
    if enum not in ENGINE_ENUMS:
        continue
    actual = ENGINE_ENUMS[enum]
    aliases = ENUM_ITEM_ALIASES.get(enum, {})
    ENUM_REMAP[enum] = {
        value: actual[name if name in actual else aliases.get(name, name)]
        for name, value in roblox_items.items()
        if name in actual or aliases.get(name, name) in actual
    }

                                                                   
SERIALIZED_ENUM_ALIASES = {
    "Part.formFactorRaw": "FormFactor",
    "Seat.formFactorRaw": "FormFactor",
    "WedgePart.formFactorRaw": "FormFactor",
    "StarterPlayer.AvatarJointUpgrade_SerializedRollout": "RolloutState",
    "StarterPlayer.LoadCharacterLayeredClothing": "LoadCharacterLayeredClothing",
    "Workspace.SignalBehavior2": "SignalBehavior",
    "Terrain.AcquisitionMethod": "TerrainAcquisitionMethod",
    "MeshPart.FluidFidelityInternal": "FluidFidelity",
    "UnionOperation.FluidFidelityInternal": "FluidFidelity",
    "Workspace.LevelOfDetail": "ModelLevelOfDetail",
    "Workspace.ModelStreamingMode": "ModelStreamingMode",
    "CylinderHandleAdornment.AdornCullingMode": "AdornCullingMode",
    "SphereHandleAdornment.AdornCullingMode": "AdornCullingMode",
    "Frame.Sink": "InputSink",
    "ImageLabel.Sink": "InputSink",
    "TextLabel.Sink": "InputSink",
    "BillboardGui.InputSinkEnabled": "RolloutState",
    "ScreenGui.InputSinkEnabled": "RolloutState",
    "SurfaceGui.InputSinkEnabled": "RolloutState",
}
def schema_enum_for(cls, prop):
    classes = ROBLOX_SCHEMA.get("classes", {})
    name = cls
    while name in classes:
        entry = classes[name]
        value = entry["enums"].get(prop)
        if value:
            return value
        name = entry["parent"]
    return None

                                                                        
                                                                               
                                                                                     
DEFAULT_CLASSES = """
Instance ArcHandles Atmosphere BasePart BlurEffect BlurImageFilter BloomEffect
BindableEvent BindableFunction BoolValue BrickColorValue Camera CFrameValue CharacterAnimator CharacterController
CharacterInput CharacterModel CharacterMotor ClickDetector CollisionController Color3Value
ColorCorrectionEffect ColorSequenceValue Configuration Decal DepthOfFieldEffect DoubleConstrainedValue
EditableMesh Folder Frame GroundDetector GuiButton GuiObject Handles Highlight Humanoid
ImageButton ImageLabel InputObject IntConstrainedValue IntValue Light LocalScript
MeshPart Model ModuleScript MovementController NumberRangeValue NumberSequenceValue
UnionOperation NegateOperation IntersectOperation HingeConstraint Weld Motor6D WeldConstraint NoCollisionConstraint RopeConstraint SpringConstraint
BallSocketConstraint PrismaticConstraint RodConstraint PlaneConstraint UniversalConstraint CylindricalConstraint LinearVelocity AlignOrientation
NumberValue ObjectValue Part PointLight PostProcessShader RayValue RemoteEvent
RemoteFunction RotationController SSAOEffect ScreenGui Script ScrollingFrame Sound
SpotLight StarterCharacterScripts StateMachine StringValue SunRaysEffect
SurfaceGui SurfaceLight SyntaxHighlighter TextBox TextButton TextLabel Tween UIBackdrop UICorner
UIGradient UIGridLayout UIListLayout UIShadow UIStroke Tool ValueBase Vector2Value
ParticleEmitter Beam Trail Clouds MaterialVariant SurfaceAppearance SpecialMesh BillboardGui Sky CylinderHandleAdornment SphereHandleAdornment BoxHandleAdornment ConeHandleAdornment LineHandleAdornment SpawnLocation
Vector3Value PlayerScripts Attachment Terrain UISizeConstraint UIPadding LocalizationTable UIAspectRatioConstraint
SoundGroup SoundEffect ChorusSoundEffect CompressorSoundEffect DistortionSoundEffect EchoSoundEffect
EqualizerSoundEffect FlangeSoundEffect PitchShiftSoundEffect ReverbSoundEffect TremoloSoundEffect
Wire AudioPlayer AudioEmitter AudioListener AudioDeviceOutput AudioDeviceInput AudioAnalyzer AudioFader
AudioEqualizer AudioFilter AudioEcho AudioChorus AudioFlanger AudioReverb AudioCompressor AudioLimiter
AudioGate AudioDistortion AudioPitchShifter AudioTremolo
""".split()
MAP_CONTENT_SERVICES = set("""
AccountService Aerodynamics AsepriteService AssetService ChangeHistoryService CharacterService CollaborationService CollectionService ConsoleService ContentProvider ContextActionService CoreGui DataStoreService Debris DialogService DiscordRPC EditorService EncodingService ExampleService ExportService ExporterService Filesystem GuiService HttpService IconService InsertService KinemiumService Lighting LocalizationService LogService LuauService MarketplaceService MaterialService MatrixService MemoryStoreService MessagingService ModService NativePluginLoader Packages PathfindingService Physics PhysicsService Players PlaytestService Plugin PluginMarketplace ProfilerService Project ReflectionService ReplicatedFirst ReplicatedStorage ReplicatorService RunService ScriptContext ScriptEditorService Selection SerializationService ServerScriptService ServerStorage SharedTableRegistry SoundService SpaceService StarterGui StarterPack StarterPlayer Stats Studio StudioService StudioThemeService TaskScheduler Teams TeleportService TemplateService TerminalService Terrain TextChatService TextService TweenService UpdateService UserInputService VRService WebviewService Window Workspace Workspace2D ZipService
""".split())
def subtree_size(inst):
    total = 1
    for child in inst.children:
        total += subtree_size(child)
    return total
def dprint(opts, message):
    if opts.debug:
        print(message)
def record_drop(opts, inst, reason):
    stats = opts.stats["dropped_classes"]
    stats[inst.cls] = stats.get(inst.cls, 0) + 1
    opts.stats["dropped_instances"] += subtree_size(inst)
    dprint(opts, "drop  %s %r subtree=%d reason=%s" % (inst.cls, inst.name, subtree_size(inst), reason))
class Inst:
    __slots__ = ("cls", "ref", "name", "archivable", "props", "attrs", "children", "parent", "is_service")
    def __init__(self, cls, ref, is_service=False):
        self.cls = cls
        self.ref = ref
        self.name = cls
        self.archivable = True
        self.props = {}                                                     
        self.attrs = []                                       
        self.children = []
        self.parent = None
        self.is_service = is_service
class Options:
    def __init__(self):
        self.enum_map = dict(DEFAULT_ENUMS)
        self.enum_overrides = {}
        self.allowed_classes = set(DEFAULT_CLASSES) | set(MAP_CONTENT_SERVICES)
        self.aliases = {
            "Texture": "Decal", "Seat": "Part", "VehicleSeat": "Part", "TrussPart": "Part",
            "StarterPlayerScripts": "PlayerScripts",
            "WedgePart": "Part", "CornerWedgePart": "Part",
        }
        self.drop_classes = set()
        self.drop_props = {"SourceAssetId"}
        self.kine_version = 8
        self.mesh_assets = {}
        self.embedded_assets = {}
        self.resolved_assets = {}
        self.script_image_occurrences = {}
        self.script_image_uris = {}
        self.embedded_asset_bytes = 0
        self.asset_workers = 4
        self.asset_verbose = False
        self.download_assets = True
        self.downloader = None
        self.root_class = "Model"
        self.plugin_entry_script = ""
        self.plugin_entry_source = ""
        self.source_overrides = {}
        self.embed_script_images = False
        self.debug = False
        self.summary = False
        self.stats = {
            "unsupported_types": {},
            "unmapped_enums": set(),
            "unmapped_enum_items": set(),
            "dropped_classes": {},
            "dropped_instances": 0,
            "kept_instances": 0,
            "services": [],
            "dropped_attributes": 0,
            "imported_unions": 0,
            "downloaded_assets": 0,
            "asset_failures": 0,
            "script_image_files": 0,
            "script_image_references": 0,
        }
                                                                             
                                                                        
                                                                             
ATTRIBUTE_NAME_MAX = 100
ATTRIBUTE_NAME_CHARS = set(
    "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_-. /"
)
def attribute_name_is_valid(name):
    raw = name.decode("utf-8", "replace") if isinstance(name, bytes) else name
    if not raw or len(raw) > ATTRIBUTE_NAME_MAX:
        return False
    if raw.startswith("RBX"):
        return False
    return all(c in ATTRIBUTE_NAME_CHARS for c in raw)
def parse_attributes(raw):
    out = []
    try:
        b = Buf(raw)
        count = b.u32()
        for _ in range(count):
            name = b.string()
            t = b.u8()
            if t == 0x02:
                out.append((name, enc_string(b.string())))
            elif t == 0x03:
                out.append((name, enc_bool(b.u8() != 0)))
            elif t == 0x05:
                out.append((name, enc_number(struct.unpack("<f", b.take(4))[0])))
            elif t == 0x06:
                out.append((name, enc_number(struct.unpack("<d", b.take(8))[0])))
            else:
                break                                                       
    except (ValueError, struct.error):
        pass
    return out
def decode_prop(t, b, n, enum_name):
    E = lambda x: ("e", x)
    if t == 0x01:
        return [("s", b.string()) for _ in range(n)]
    if t == 0x02:
        return [("b", b.u8() != 0) for _ in range(n)]
    if t == 0x03:
        return [E(enc_number(float(v))) for v in b.ints(n)]
    if t == 0x04:
        return [E(enc_number(v)) for v in b.floats(n)]
    if t == 0x05:
        return [E(enc_number(struct.unpack("<d", b.take(8))[0])) for _ in range(n)]
    if t == 0x06:        
        sc, off = b.floats(n), b.ints(n)
        return [E(enc_ud(DT_UDIM, struct.pack("<ff", sc[i], float(off[i])))) for i in range(n)]
    if t == 0x07:         
        sx, sy, ox, oy = b.floats(n), b.floats(n), b.ints(n), b.ints(n)
        return [E(enc_ud(DT_UDIM2, struct.pack("<ffff", sx[i], float(ox[i]), sy[i], float(oy[i])))) for i in range(n)]
    if t == 0x09:                                                          
        out = []
        for _ in range(n):
            m = b.u8()
            top, bottom, left, right, front, back = (m >> 1) & 1, (m >> 4) & 1, (m >> 3) & 1, m & 1, (m >> 5) & 1, (m >> 2) & 1
            out.append(E(enc_ud(DT_FACES, bytes([top, bottom, left, right, front, back]))))
        return out
    if t == 0x0A:                      
        out = []
        for _ in range(n):
            m = b.u8()
            out.append(E(enc_ud(DT_AXES, bytes([m & 1, (m >> 1) & 1, (m >> 2) & 1]))))
        return out
    if t == 0x0B:              
        return [E(enc_ud(DT_BRICKCOLOR, struct.pack("<i", v))) for v in b.raw_u32s(n)]
    if t == 0x0C:          
        r, g, bl = b.floats(n), b.floats(n), b.floats(n)
        return [E(enc_ud(DT_COLOR3, struct.pack("<fff", r[i], g[i], bl[i]))) for i in range(n)]
    if t == 0x0D:           
        x, y = b.floats(n), b.floats(n)
        return [E(enc_ud(DT_VECTOR2, struct.pack("<ff", x[i], y[i]))) for i in range(n)]
    if t == 0x0E:           
        x, y, z = b.floats(n), b.floats(n), b.floats(n)
        return [E(enc_vector3(x[i], y[i], z[i])) for i in range(n)]
    if t == 0x10:          
        rots = []
        for _ in range(n):
            rid = b.u8()
            if rid == 0:
                rots.append(b.le_floats(9))
            elif rid in ROTATIONS:
                rots.append(ROTATIONS[rid])
            else:
                raise ValueError("unknown CFrame rotation id %#x" % rid)
        x, y, z = b.floats(n), b.floats(n), b.floats(n)
        return [E(enc_ud(DT_CFRAME, struct.pack("<12f", x[i], y[i], z[i], *rots[i]))) for i in range(n)]
    if t == 0x12:                
        vals = b.raw_u32s(n)
        if enum_name is None:
            return None
        remap = ENUM_REMAP.get(enum_name)
        if remap is not None:                                                   
            return [E(enc_enum(enum_name, remap[v])) if v in remap else None for v in vals]
        return [E(enc_enum(enum_name, v)) for v in vals]
    if t == 0x14:                
        return [E(enc_ud(DT_VECTOR3INT16, b.take(6))) for _ in range(n)]
    if t == 0x15:                  
        out = []
        for _ in range(n):
            cnt = b.u32()
            pts = [struct.unpack("<3f", b.take(12)) for _ in range(cnt)]
            out.append(E(enc_ud(DT_NUMBERSEQUENCE, struct.pack("<I", cnt) + b"".join(struct.pack("<3f", *p) for p in pts))))
        return out
    if t == 0x16:                                                            
        out = []
        for _ in range(n):
            cnt = b.u32()
            body = b""
            for _ in range(cnt):
                tm, r, g, bl, _env = struct.unpack("<5f", b.take(20))
                body += struct.pack("<4f", tm, r, g, bl)
            out.append(E(enc_ud(DT_COLORSEQUENCE, struct.pack("<I", cnt) + body)))
        return out
    if t == 0x17:               
        return [E(enc_ud(DT_NUMBERRANGE, b.take(8))) for _ in range(n)]
    if t == 0x19:                                                               
        out = []
        for _ in range(n):
            flags = b.u8()
            if flags & 1:
                                                                            
                                                                             
                body = b.take(20)
                if flags & 2:
                    b.take(4)
                out.append(E(enc_ud(DT_PHYSICALPROPERTIES, body)))
            else:
                                                                          
                                                                      
                out.append(None)
        return out
    if t == 0x1A:               
        r, g, bl = b.take(n), b.take(n), b.take(n)
        return [E(enc_ud(DT_COLOR3, struct.pack("<fff", r[i] / 255.0, g[i] / 255.0, bl[i] / 255.0))) for i in range(n)]
    if t == 0x1B:         
        return [E(enc_number(float(v))) for v in b.ints64(n)]                                                        
    if t == 0x22:                                                                
                                                        
        types = b.ints(n)
        uri_count = b.u32()
        if uri_count != types.count(1):
            raise ValueError("Content URI count does not match source types")
        uris = iter([b.string() for _ in range(uri_count)])
        object_count = b.u32()
        b.refs(object_count)
        external_count = b.u32()
        b.take(external_count * 4)
                                                                
        return [("s", next(uris)) if source == 1 else None for source in types]
    if t == 0x20:        
        out = []
        for _ in range(n):
            family = b.string()
            weight = struct.unpack("<H", b.take(2))[0]
            style = b.u8()
            b.string()                  
            out.append(E(enc_ud(DT_FONT, kstr(family) + struct.pack("<qq", weight, style))))
        return out
    return None                                                               
                                                                             
                                                      
                                                                             

def content_id(data):
                                                                      
    value = 14695981039346656037
    for byte in data:
        value = ((value ^ byte) * 1099511628211) & 0xFFFFFFFFFFFFFFFF
    return f"{((value ^ len(data)) * 1099511628211) & 0xFFFFFFFFFFFFFFFF:016x}"


def encoded_string_bytes(value):
    if not isinstance(value, bytes) or not value or value[0] != TAG_STRING:
        return None
    number, shift, index = 0, 0, 1
    for _ in range(5):
        if index >= len(value):
            return None
        b = value[index]
        index += 1
        number |= (b & 0x7f) << shift
        if not b & 0x80:
            return value[index:] if index + number == len(value) else None
        shift += 7
    return None


def asset_extension(data, kind):
    if data.startswith(b"\x89PNG\r\n\x1a\n"):
        return ".png"
    if data.startswith(b"\xff\xd8\xff"):
        return ".jpg"
    if data.startswith(b"RIFF") and data[8:12] == b"WEBP":
        return ".webp"
    if data.startswith((b"GIF87a", b"GIF89a")):
        return ".gif"
    if data.startswith(b"OggS"):
        return ".ogg"
    if data.startswith(b"RIFF") and data[8:12] == b"WAVE":
        return ".wav"
    if data.startswith(b"fLaC"):
        return ".flac"
    if data.startswith(b"ID3") or (len(data) > 2 and data[0] == 0xff and data[1] & 0xe0 == 0xe0):
        return ".mp3"
    if data.startswith(b"glTF"):
        return ".glb"
    if data.lstrip().startswith((b"v ", b"# OBJ")):
        return ".obj"
    if data.startswith(b"version "):
        return ".mesh"
    return None


def _draco_normals_from_decoded(decoded, point_count):
    normals = getattr(decoded, "normals", None)
    if normals is not None:
        return normals
    for attr in getattr(decoded, "attributes", None) or ():
        if (isinstance(attr, dict)
                and attr.get("attribute_type") == 4
                and attr.get("unique_id") == 1
                and attr.get("num_components") == 3
                and attr.get("data") is not None
                and len(attr["data"]) == point_count):
            return attr["data"]
    return None


_DRACO_UV_HELPER = (
    "import struct, sys, DracoPy, numpy as np\n"
    "d = DracoPy.decode(sys.stdin.buffer.read())\n"
    "pts = np.asarray(d.points, dtype='<f4').reshape(-1, 3)\n"
    "fcs = np.asarray(d.faces, dtype='<u4').reshape(-1, 3)\n"
    "nrm = getattr(d, 'normals', None)\n"
    "if nrm is None:\n"
    "  for a in getattr(d, 'attributes', None) or ():\n"
    "    if isinstance(a, dict) and a.get('attribute_type') == 4 and a.get('unique_id') == 1 and a.get('num_components') == 3 and a.get('data') is not None and len(a['data']) == len(pts):\n"
    "      nrm = a['data']; break\n"
    "nrm_arr = np.asarray(nrm, dtype='<f4').reshape(-1, 3) if nrm is not None else np.empty((0, 3), dtype='<f4')\n"
    "uv = getattr(d, 'tex_coord', None)\n"
    "uv_arr = np.asarray(uv, dtype='<f4').reshape(-1, 2) if uv is not None else np.empty((0, 2), dtype='<f4')\n"
    "out = sys.stdout.buffer\n"
    "out.write(struct.pack('<4I', len(pts), len(fcs), len(nrm_arr), len(uv_arr)))\n"
    "out.write(pts.tobytes())\n"
    "out.write(fcs.tobytes())\n"
    "out.write(nrm_arr.tobytes())\n"
    "out.write(uv_arr.tobytes())\n"
)


def _decode_draco_stream(stream):
    try:
        import DracoPy
    except ImportError:
        uv_bin = shutil.which("uv")
        if not uv_bin:
            raise ValueError("FileMesh v7 requires optional 'pip install DracoPy numpy'") from None
        proc = subprocess.run(
            [uv_bin, "run", "--quiet", "--with", "DracoPy", "--with", "numpy", "python", "-c", _DRACO_UV_HELPER],
            input=stream,
            capture_output=True,
            check=False,
        )
        if proc.returncode != 0 or len(proc.stdout) < 16:
            detail = proc.stderr.decode("utf-8", "replace").strip() or f"exit {proc.returncode}"
            raise ValueError(f"could not decode Draco FileMesh: {detail}")
        n_pts, n_fcs, n_nrm, n_uv = struct.unpack_from("<4I", proc.stdout, 0)
        off = 16
        expected = off + n_pts * 12 + n_fcs * 12 + n_nrm * 12 + n_uv * 8
        if len(proc.stdout) != expected:
            raise ValueError("could not decode Draco FileMesh: truncated helper output")
        vertices = list(struct.iter_unpack("<3f", proc.stdout[off:off + n_pts * 12]))
        off += n_pts * 12
        faces = list(struct.iter_unpack("<3I", proc.stdout[off:off + n_fcs * 12]))
        off += n_fcs * 12
        normals = list(struct.iter_unpack("<3f", proc.stdout[off:off + n_nrm * 12])) if n_nrm else []
        off += n_nrm * 12
        uvs = list(struct.iter_unpack("<2f", proc.stdout[off:off + n_uv * 8])) if n_uv else []
        return vertices, faces, normals, uvs
    try:
        decoded = DracoPy.decode(stream)
        vertices = [tuple(float(x) for x in row) for row in decoded.points]
        faces = [tuple(int(x) for x in row) for row in decoded.faces]
        draco_normals = _draco_normals_from_decoded(decoded, len(vertices))
        draco_uvs = getattr(decoded, "tex_coord", None)
        normals = [tuple(float(x) for x in row) for row in draco_normals] if draco_normals is not None else []
        uvs = [tuple(float(x) for x in row) for row in draco_uvs] if draco_uvs is not None else []
        return vertices, faces, normals, uvs
    except Exception as exc:
        raise ValueError(f"could not decode Draco FileMesh: {exc}") from exc


def filemesh_to_obj(data):
    """Convert FileMesh 1-5's static LOD0 geometry to OBJ.

    Bone/skin deformation is intentionally not exported; v6+ chunked and
    Draco-encoded formats require a separate decoder.
    """
    header, separator, remainder = data.partition(b"\n")
    if not separator or not header.startswith(b"version "):
        raise ValueError("not a Roblox FileMesh")
    version = header[8:].decode("ascii", "replace")
    if version in ("1.00", "1.01"):
        countline, separator, body = remainder.partition(b"\n")
        if not separator:
            raise ValueError("missing FileMesh face count")
        face_count = int(countline.strip())
        if face_count < 0 or face_count > 1_000_000:
            raise ValueError("invalid FileMesh face count")
        triplets = re.findall(rb"\[([^]\r\n]+)\]", body)
        if len(triplets) != face_count * 9:
            raise ValueError("invalid FileMesh v1 vertex data")
        vertices, normals, uvs = [], [], []
        for n in range(0, len(triplets), 3):
            pos = tuple(float(x.strip()) for x in triplets[n].split(b","))
            norm = tuple(float(x.strip()) for x in triplets[n + 1].split(b","))
            uv = tuple(float(x.strip()) for x in triplets[n + 2].split(b","))
            if len(pos) != 3 or len(norm) != 3 or len(uv) != 3:
                raise ValueError("invalid FileMesh v1 vertex")
            vertices.append(tuple(v * 0.5 if version == "1.00" else v for v in pos))
            normals.append(norm)
            uvs.append((uv[0], 1.0 - uv[1]))
        faces = [(i, i + 1, i + 2) for i in range(0, len(vertices), 3)]
    elif version in ("6.00", "7.00"):
        chunks = {}
        offset = 0
        while offset < len(remainder):
            if offset + 16 > len(remainder):
                raise ValueError("truncated FileMesh chunk header")
            name = remainder[offset:offset + 8].rstrip(b"\x00")
            chunk_version, size = struct.unpack_from("<II", remainder, offset + 8)
            offset += 16
            if size > len(remainder) - offset:
                raise ValueError("truncated FileMesh chunk")
            chunks[name] = (chunk_version, remainder[offset:offset + size])
            offset += size
        if b"COREMESH" not in chunks:
            raise ValueError("FileMesh has no COREMESH chunk")
        core_version, core = chunks[b"COREMESH"]
        if core_version == 1:
            if len(core) < 8:
                raise ValueError("truncated COREMESH")
            vertex_count = struct.unpack_from("<I", core)[0]
            if not 0 < vertex_count <= 3_000_000:
                raise ValueError("invalid COREMESH vertex count")
            offset = 4
            if offset + vertex_count * 40 + 4 > len(core):
                raise ValueError("truncated COREMESH vertices")
            vertices, normals, uvs = [], [], []
            for i in range(vertex_count):
                numbers = struct.unpack_from("<8f", core, offset + i * 40)
                vertices.append(numbers[:3])
                normals.append(numbers[3:6])
                uvs.append(numbers[6:8])
            offset += vertex_count * 40
            face_count = struct.unpack_from("<I", core, offset)[0]
            offset += 4
            if not 0 < face_count <= 3_000_000 or offset + face_count * 12 > len(core):
                raise ValueError("invalid COREMESH face count")
            faces = list(struct.iter_unpack("<III", core[offset:offset + face_count * 12]))
        elif core_version == 2:
            if len(core) < 4:
                raise ValueError("truncated Draco COREMESH")
            stream_size = struct.unpack_from("<I", core)[0]
            if stream_size <= 0 or 4 + stream_size > len(core):
                raise ValueError("invalid FileMesh Draco stream")
            vertices, faces, normals, uvs = _decode_draco_stream(core[4:4 + stream_size])
        else:
            raise ValueError("unsupported COREMESH chunk version")
        if b"LODS" in chunks:
            lod_version, lod_data = chunks[b"LODS"]
            if lod_version == 1 and len(lod_data) >= 7:
                count = struct.unpack_from("<I", lod_data, 3)[0]
                if 2 <= count <= (len(lod_data) - 7) // 4:
                    lods = struct.unpack_from("<" + "I" * count, lod_data, 7)
                    if 0 <= lods[0] < lods[1] <= len(faces):
                        faces = faces[lods[0]:lods[1]]
    else:
        if version not in ("2.00", "3.00", "3.01", "4.00", "4.01", "5.00", "5.01"):
            raise ValueError("unsupported Roblox FileMesh " + version + " (requires a v6/v7 decoder)")
        if len(remainder) < 24:
            raise ValueError("truncated FileMesh header")
        if version.startswith("2."):
            header_size, vertex_stride, face_stride, vertex_count, face_count = struct.unpack_from("<HBBII", remainder)
            offset = header_size
            lod_count = 0
            bones = 0
        elif version.startswith("3."):
            header_size, vertex_stride, face_stride, lod_stride, lod_count, vertex_count, face_count = struct.unpack_from("<HBBHHII", remainder)
            if lod_stride != 4:
                raise ValueError("unsupported FileMesh LOD format")
            offset = header_size
            bones = 0
        else:
            header_size, _, vertex_count, face_count, lod_count, bones, _, _, _, _ = struct.unpack_from("<HHIIHHIHBB", remainder)
            if header_size not in (24, 32):
                raise ValueError("unsupported FileMesh header size")
            vertex_stride, face_stride = 40, 12
            offset = header_size
        if not 0 < vertex_count <= 3_000_000 or not 0 < face_count <= 3_000_000:
            raise ValueError("invalid FileMesh geometry counts")
        if vertex_stride not in (36, 40) or face_stride != 12:
            raise ValueError("unsupported FileMesh record stride")
        if offset + vertex_count * vertex_stride > len(remainder):
            raise ValueError("truncated FileMesh vertices")
        vertices, normals, uvs = [], [], []
        for i in range(vertex_count):
            numbers = struct.unpack_from("<8f", remainder, offset + i * vertex_stride)
            vertices.append(numbers[:3])
            normals.append(numbers[3:6])
            uvs.append(numbers[6:8])
        offset += vertex_count * vertex_stride
        if bones:
            offset += vertex_count * 8
        if offset + face_count * 12 + lod_count * 4 > len(remainder):
            raise ValueError("truncated FileMesh triangles/LODs")
        faces = list(struct.iter_unpack("<3I", remainder[offset:offset + face_count * 12]))
        offset += face_count * 12
        if lod_count >= 2:
            lods = struct.unpack_from("<" + "I" * lod_count, remainder, offset)
            if not 0 <= lods[0] < lods[1] <= len(faces):
                raise ValueError("invalid FileMesh LOD0 range")
            faces = faces[lods[0]:lods[1]]
    if not vertices or not faces or max(max(f) for f in faces) >= len(vertices):
        raise ValueError("invalid FileMesh indices")
    if any(not math.isfinite(v) for row in vertices for v in row):
        raise ValueError("non-finite FileMesh vertex")
    if not all(math.isfinite(v) for row in uvs for v in row):
        uvs = []
    if not all(math.isfinite(v) for row in normals for v in row):
        normals = []
                                                                         
                                                                  
    axes = list(zip(*vertices))
    mins, maxes = [min(a) for a in axes], [max(a) for a in axes]
    center = [(lo + hi) / 2 for lo, hi in zip(mins, maxes)]
    halves = [(hi - lo) / 2 for lo, hi in zip(mins, maxes)]
    lines = []
    for xyz in vertices:
        lines.append("v " + " ".join(f"{(v - c) / h if h else 0:.9g}" for v, c, h in zip(xyz, center, halves)) + "\n")
    if uvs:
        lines.extend(f"vt {uv[0]:.9g} {uv[1]:.9g}\n" for uv in uvs)
    if normals:
        for normal in normals:
            scaled = [v * h for v, h in zip(normal, halves)]
            magnitude = math.hypot(*scaled)
            if not magnitude:
                scaled, magnitude = list(normal), math.hypot(*normal)
            lines.append("vn " + " ".join(f"{v / magnitude if magnitude else 0:.9g}" for v in scaled) + "\n")
    for f in faces:
        corners = []
        for i in f:
            n = i + 1
            corners.append(f"{n}/{n}/{n}" if uvs and normals else f"{n}/{n}" if uvs else f"{n}//{n}" if normals else str(n))
        lines.append("f " + " ".join(corners) + "\n")
    return "".join(lines).encode("ascii")


class RestrictedRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        if not RobloxDownloader.allowed_host(newurl):
            raise ValueError("asset delivery returned a URL outside Roblox's CDN")
        redirected = super().redirect_request(req, fp, code, msg, headers, newurl)
        if redirected:
                                                                      
            for key in list(redirected.headers):
                if key.lower() in ("cookie", "x-api-key", "authorization"):
                    del redirected.headers[key]
        return redirected


class RobloxDownloader:
    def __init__(self, api_key="", cookie="", timeout=8.0, retries=1, cache_dir=None):
        self.api_key = api_key
        self.cookie = cookie
        self.timeout = timeout
        self.retries = retries
        self.cache_dir = cache_dir
        self.opener = urllib.request.build_opener(RestrictedRedirect())
        self.cache = {}

    @staticmethod
    def allowed_host(url):
        u = urllib.parse.urlsplit(url)
        host = (u.hostname or "").lower()
        return u.scheme == "https" and (
            host in ("assetdelivery.roblox.com", "apis.roblox.com", "rbxcdn.com")
            or host.endswith(".rbxcdn.com")
            or host.endswith(".roblox.com")
        )

    def get(self, url, *, authenticated=False):
        if not self.allowed_host(url):
            raise ValueError("asset delivery returned an untrusted host")
        headers = {"User-Agent": "Kinemium-RBXM-Importer/1.1", "Accept": "*/*"}
        hostname = urllib.parse.urlsplit(url).hostname
        if authenticated and hostname == "apis.roblox.com" and self.api_key:
            headers["x-api-key"] = self.api_key
        elif authenticated and hostname == "assetdelivery.roblox.com" and self.cookie:
            headers["Cookie"] = ".ROBLOSECURITY=" + self.cookie
        request = urllib.request.Request(url, headers=headers)
        for attempt in range(self.retries + 1):
            try:
                with self.opener.open(request, timeout=self.timeout) as response:
                    content_len = response.headers.get("Content-Length")
                    if content_len and int(content_len) > MAX_ASSET_BYTES:
                        raise ValueError("asset exceeds the 32 MiB size limit")
                                                                                 
                                                                                   
                    data = response.read(MAX_ASSET_BYTES + 1)
                    if len(data) > MAX_ASSET_BYTES:
                        raise ValueError("asset exceeds the 32 MiB size limit")
                    return data
            except urllib.error.HTTPError as exc:
                if exc.code not in (429, 500, 502, 503, 504) or attempt >= self.retries:
                    raise ValueError(f"HTTP {exc.code} from Roblox delivery") from exc
                time.sleep(min(1 + attempt, 3))
            except (TimeoutError, OSError) as exc:
                if attempt >= self.retries:
                    raise ValueError(f"network request failed: {exc}") from exc
        raise ValueError("Roblox download retry limit reached")

    def fetch(self, asset_id):
                                                                              
                                                                      
        if asset_id in self.cache:
            result = self.cache[asset_id]
            if isinstance(result, Exception):
                raise result
            return result
        disk_path = None
        if self.cache_dir:
            disk_path = os.path.join(self.cache_dir, asset_id + ".bin")
            try:
                with open(disk_path, "rb") as file:
                    cached = file.read(MAX_ASSET_BYTES + 1)
                if cached and len(cached) <= MAX_ASSET_BYTES:
                    self.cache[asset_id] = cached
                    return cached
            except FileNotFoundError:
                pass
        try:
            if self.api_key:
                url = f"https://apis.roblox.com/asset-delivery-api/v1/assetId/{asset_id}"
            else:
                url = f"https://assetdelivery.roblox.com/v2/assetId/{asset_id}"
            data = self.get(url, authenticated=True)
                                                                             
                                                                          
            for _ in range(3):
                if not data.lstrip().startswith(b"{"):
                    break
                try:
                    metadata = json.loads(data)
                except (ValueError, UnicodeDecodeError):
                    break
                if not isinstance(metadata, dict):
                    break
                locations = metadata.get("locations") or []
                location = next((entry.get("location") for entry in locations
                                 if isinstance(entry, dict) and entry.get("location")), None)
                location = location or metadata.get("location")
                if not location:
                    details = metadata.get("errors", metadata.get("message", "no CDN location"))
                    raise ValueError("asset delivery response: " + str(details)[:140])
                data = self.get(location)
            if data.lstrip().startswith((b"{", b"[")):
                raise ValueError("asset endpoint returned JSON instead of asset bytes")
            if not data:
                raise ValueError("asset endpoint returned an empty file")
            if data.lstrip()[:16].lower().startswith((b"<!doctype html", b"<html")):
                raise ValueError("asset endpoint returned HTML, possibly an access/login error")
            self.cache[asset_id] = data
            if disk_path:
                try:
                    os.makedirs(self.cache_dir, exist_ok=True, mode=0o700)
                    tmp_path = disk_path + ".tmp-" + str(threading.get_ident())
                    with open(tmp_path, "wb") as file:
                        file.write(data)
                    os.replace(tmp_path, disk_path)
                except OSError:
                    pass                                                 
            return data
        except (OSError, ValueError, urllib.error.HTTPError) as exc:
            self.cache[asset_id] = exc
            raise


def extract_container_asset_target(data, kind):
    """Resolve a Roblox Decal/MeshPart wrapper to its actual payload ID.

    Roblox asset IDs may designate a model/XML container instead of the actual
    texture or FileMesh. Follow only explicit Content properties, never URLs in
    scripts or arbitrary text, and never arbitrary website URLs.
    """
    properties = (("Texture", "Image", "TextureId", "ColorMap")
                  if kind == ASSET_TEXTURE else
                  ("MeshId", "MeshContent") if kind == ASSET_MESH else ())
    if not properties or len(data) > 8 * 1024 * 1024:
        return None
    candidates = []
    if data.lstrip().startswith(b"<"):
        try:
            root = ET.fromstring(data)
        except ET.ParseError:
            return None
        for item in root.iter():
            name = item.attrib.get("name")
            if name not in properties:
                continue
            for node in item.iter():
                tag = node.tag.rsplit("}", 1)[-1].lower()
                if tag in ("url", "string", "content") and node.text:
                    candidates.append(node.text.strip())
    elif data.startswith(b"<roblox!"):
                                                                               
                                                                         
        try:
            embedded = parse_rbxm(data, Options())
        except (ValueError, IndexError, struct.error):
            return None
        stack = list(embedded)
        while stack:
            inst = stack.pop()
            stack.extend(inst.children)
            for key in properties:
                raw = encoded_string_bytes(inst.props.get(key))
                if raw is not None:
                    candidates.append(raw.decode("utf-8", "replace"))
    for candidate in candidates:
        match = RBX_ASSET_ID.fullmatch(candidate)
        if match:
            return match.group(1)
    return None


def describe_payload(data):
    if data.lstrip().startswith(b"<"):
        return "Roblox XML/model wrapper without a usable content ID"
    if data.startswith(b"<roblox!"):
        return "Roblox binary model without a usable content ID"
    if data.lstrip().startswith((b"<!DOCTYPE html", b"<html")):
        return "HTML response (possibly an access or login error)"
    return "unrecognized binary signature " + data[:12].hex(" ")


def resolve_asset(downloader, asset_id, kind):
    seen = set()
    current_id = asset_id
    for depth in range(4):
        if current_id in seen:
            raise ValueError("asset container references form a cycle")
        seen.add(current_id)
        data = downloader.fetch(current_id)
        if len(data) > MAX_ASSET_BYTES:
            raise ValueError("asset exceeds the KINE per-asset size limit")
        if data.startswith(b"\x1f\x8b"):
            decompressor = zlib.decompressobj(16 + zlib.MAX_WBITS)
            expanded = decompressor.decompress(data, MAX_ASSET_BYTES + 1)
            if len(expanded) > MAX_ASSET_BYTES or not decompressor.eof:
                raise ValueError("compressed asset exceeds the KINE per-asset size limit")
            data = expanded
        ext = asset_extension(data, kind)
        accepted = {
            ASSET_TEXTURE: (".png", ".jpg", ".webp", ".gif"),
            ASSET_MESH: (".obj", ".glb", ".mesh"),
            ASSET_AUDIO: (".ogg", ".wav", ".mp3", ".flac"),
        }.get(kind)
        if accepted is None:
            if ext:
                return data, ext
        elif ext in accepted:
            if kind == ASSET_MESH and ext == ".mesh":
                converted = filemesh_to_obj(data)
                if len(converted) > MAX_ASSET_BYTES:
                    raise ValueError("converted OBJ exceeds the KINE per-asset size limit")
                return converted, ".obj"
            return data, ext
        target = extract_container_asset_target(data, kind)
        if target and target != current_id:
            current_id = target
            continue
        label = {ASSET_TEXTURE: "image", ASSET_MESH: "mesh", ASSET_AUDIO: "audio"}.get(kind, "asset")
        raise ValueError(f"not a supported {label}: {describe_payload(data)}")
    raise ValueError("nested asset references exceed four levels")


                                                                             
                                                                  
                                                                             
                                                                               
                                                                              
                                                                                  
LUA_IMAGE_PROPERTIES = {
    "Image", "HoverImage", "PressedImage", "ImageContent", "IconAssetId",
    "Texture", "TextureId", "TextureContent", "ColorMap", "AlbedoMap",
    "NormalMap", "RoughnessMap", "MetalnessMap", "EmissiveMap", "EmissiveMask",
    "ColorMapContent", "NormalMapContent", "RoughnessMapContent", "MetalnessMapContent",
    "EmissiveMaskContent",
    "SkyboxRt", "SkyboxLf", "SkyboxUp", "SkyboxDn", "SkyboxBk", "SkyboxFt",
    "SunTextureId", "MoonTextureId", "logo", "syncedLogo",
}
LUA_SOUND_PROPERTIES = {"SoundId", "SoundContent", "Asset", "AudioContent"}
LUA_NAME = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")
LUA_LONG_OPEN = re.compile(r"\[(=*)\[")


def luau_tokens(source):
    """Yield (kind, text, start, end), excluding comments and whitespace."""
    i, size = 0, len(source)
    while i < size:
        start = i
        ch = source[i]
        if ch.isspace():
            i += 1
            continue
        if source.startswith("--", i):
            i += 2
            long = LUA_LONG_OPEN.match(source, i)
            if long:
                i += len(long.group())
                close = "]" + long.group(1) + "]"
                end = source.find(close, i)
                i = size if end < 0 else end + len(close)
            else:
                end = source.find("\n", i)
                i = size if end < 0 else end
            continue
        long = LUA_LONG_OPEN.match(source, i) if ch == "[" else None
        if long:
            i += len(long.group())
            close = "]" + long.group(1) + "]"
            end = source.find(close, i)
            i = size if end < 0 else end + len(close)
            yield ("string", source[start:i], start, i)
            continue
        if ch in ("'", '"', chr(96)):
            i += 1
            while i < size:
                if source[i] == "\\":
                    i += 2
                elif source[i] == ch:
                    i += 1
                    break
                else:
                    i += 1
                                                                       
            yield ("template" if ch == chr(96) else "string", source[start:i], start, i)
            continue
        if ch.isalpha() or ch == "_":
            i += 1
            while i < size and (source[i].isalnum() or source[i] == "_"):
                i += 1
            yield ("ident", source[start:i], start, i)
            continue
        if ch.isdigit():
            i += 1
            while i < size and (source[i].isalnum() or source[i] in "._"):
                i += 1
            yield ("number", source[start:i], start, i)
            continue
        op = next((op for op in ("...", "==", "~=", "<=", ">=", "+=", "-=", "*=", "/=", "..", "::")
                   if source.startswith(op, i)), None)
        if op:
            i += len(op)
            yield ("op", op, start, i)
        else:
            i += 1
            yield ("op", ch, start, i)


def luau_literal_value(token):
    """Decode ordinary string content only when escapes cannot change it."""
    kind, raw, _, _ = token
    if kind != "string":
        return None
    if raw.startswith(("'", '"')) and len(raw) >= 2 and raw[-1] == raw[0]:
        value = raw[1:-1]
        return value if "\\" not in value else None
    match = re.match(r"^\[(=*)\[", raw)
    if match:
        close = "]" + match.group(1) + "]"
        if raw.endswith(close):
            return raw[len(match.group()):-len(close)]
    return None


def luau_path(tokens, pos):
    """Parse a static identifier path: options.Car or options['Car']."""
    if pos >= len(tokens) or tokens[pos][0] != "ident":
        return None, pos
    names = [tokens[pos][1]]
    i = pos + 1
    while i + 1 < len(tokens):
        if tokens[i][1] == "." and tokens[i + 1][0] == "ident":
            names.append(tokens[i + 1][1])
            i += 2
        elif (i + 2 < len(tokens) and tokens[i][1] == "["
              and tokens[i + 2][1] == "]"):
            key = luau_literal_value(tokens[i + 1])
            if key is None or not LUA_NAME.fullmatch(key):
                break
            names.append(key)
            i += 3
        else:
            break
    return ".".join(names), i


def luau_rhs(tokens, pos, source):
    """Return an unambiguous string literal or a statically named reference."""
    if pos >= len(tokens):
        return None
    token = tokens[pos]
    if token[0] == "string":
        value = luau_literal_value(token)
        parsed = ("literal", value, token[2], token[3]) if value is not None else None
        end = pos + 1
    else:
        path, end = luau_path(tokens, pos)
        parsed = ("ref", path) if path is not None else None
    if not parsed:
        return None
    if end < len(tokens):
        next_token = tokens[end]
        if next_token[1] not in (",", ";", "}", ")"):
                                                                          
                                                                           
            between = source[tokens[end - 1][3]:next_token[2]]
            if "\n" not in between or next_token[1] in ("..", ".", "+", "-", "*", "/", "%", "^"):
                return None
    return parsed


def luau_table_fields(tokens, start, prefix, source, assignments):
    """Collect constant fields in a table constructor, including nested ones."""
    depth = 1
    i = start + 1
    while i < len(tokens) and depth:
        if tokens[i][1] == "{":
            depth += 1
            i += 1
            continue
        if tokens[i][1] == "}":
            depth -= 1
            i += 1
            continue
        if depth != 1:
            i += 1
            continue
        key = None
        end = i + 1
        if tokens[i][0] == "ident":
            key = tokens[i][1]
        elif (tokens[i][1] == "[" and i + 2 < len(tokens)
              and tokens[i + 2][1] == "]"):
            key = luau_literal_value(tokens[i + 1])
            end = i + 3
        if key and LUA_NAME.fullmatch(key) and end < len(tokens) and tokens[end][1] == "=":
            lhs = prefix + "." + key
            rhs_start = end + 1
            if rhs_start < len(tokens) and tokens[rhs_start][1] == "{":
                luau_table_fields(tokens, rhs_start, lhs, source, assignments)
            else:
                rhs = luau_rhs(tokens, rhs_start, source)
                if rhs:
                    assignments.setdefault(lhs, []).append(rhs)
        i += 1


def scan_luau_image_literals(source, properties=None):
    """Return unique (start, end, numeric_asset_id) spans for asset-bound IDs.

    Reverse dataflow resolves static references across order-independent
    assignments, e.g. local a = options.Car; img.Image = a; and table fields.
    Expressions, dynamic keys and scripts linked through require() are not
    evaluated; unsupported patterns are preserved unchanged.
    """
    properties = LUA_IMAGE_PROPERTIES if properties is None else properties
    tokens = list(luau_tokens(source))
    assignments = {}
    for i, token in enumerate(tokens):
        if token[0] != "ident" or (i and tokens[i - 1][1] in (".", ":")):
            continue
        lhs, end = luau_path(tokens, i)
        if not lhs or end >= len(tokens) or tokens[end][1] != "=":
            continue
        rhs_start = end + 1
        if rhs_start < len(tokens) and tokens[rhs_start][1] == "{":
            luau_table_fields(tokens, rhs_start, lhs, source, assignments)
        rhs = luau_rhs(tokens, rhs_start, source)
        if rhs:
            assignments.setdefault(lhs, []).append(rhs)

                                                                        
                                                                   
    pending = [lhs for lhs in assignments
               if "." in lhs and lhs.rsplit(".", 1)[-1] in properties]
    visited, selected = set(), {}
    while pending:
        lhs = pending.pop()
        if lhs in visited:
            continue
        visited.add(lhs)
        for rhs in assignments.get(lhs, ()):
            if rhs[0] == "ref":
                pending.append(rhs[1])
            elif rhs[0] == "literal":
                match = RBX_ASSET_ID.fullmatch(rhs[1])
                if match:
                    selected[(rhs[2], rhs[3])] = match.group(1)
    for i, token in enumerate(tokens):
        if token[0] != "ident" or token[1] not in properties:
            continue
        if i + 2 >= len(tokens) or tokens[i + 1][1] != "=":
            continue
        literal = luau_rhs(tokens, i + 2, source)
        if literal and literal[0] == "literal":
            match = RBX_ASSET_ID.fullmatch(literal[1])
            if match:
                selected[(literal[2], literal[3])] = match.group(1)
    return [(start, end, asset_id) for (start, end), asset_id in sorted(selected.items())]


def rewrite_luau_image_literals(source, occurrences, project_uris):
    """Substitute only successfully downloaded asset literal spans."""
    for start, end, asset_id, kind in reversed(occurrences):
        uri = project_uris.get((asset_id, kind))
        if uri:
            source = source[:start] + json.dumps(uri) + source[end:]
    return source


def iter_script_image_references(inst, opts):
    if inst.cls not in ("Script", "LocalScript", "ModuleScript"):
        return
    if "Source" in opts.drop_props or inst.cls + ".Source" in opts.drop_props:
        return
    raw = encoded_string_bytes(inst.props.get("Source"))
    if raw is None:
        return
    try:
        source = raw.decode("utf-8")
    except UnicodeDecodeError:
        return

    by_span = {
        (start, end): (asset_id, ASSET_TEXTURE)
        for start, end, asset_id in scan_luau_image_literals(source)
    }
    for start, end, asset_id in scan_luau_image_literals(source, LUA_SOUND_PROPERTIES):
        by_span[(start, end)] = (asset_id, ASSET_AUDIO)

    if opts.embed_script_images:
        name = inst.name.decode("utf-8", "replace") if isinstance(inst.name, bytes) else inst.name
        if name in ("Assets", "ImageAssets", "Icons", "AudioAssets"):
            tokens = list(luau_tokens(source))
            table_kinds = []
            for i, token in enumerate(tokens):
                if token[1] == "{":
                    field = None
                    if i >= 2 and tokens[i - 1][1] == "=":
                        prior = tokens[i - 2]
                        if prior[0] == "ident":
                            field = prior[1]
                        elif prior[1] == "]" and i >= 4 and tokens[i - 4][1] == "[":
                            field = luau_literal_value(tokens[i - 3])
                    inherited = table_kinds[-1] if table_kinds else ASSET_TEXTURE
                    table_kinds.append(ASSET_AUDIO if field in ("Sounds", "Audio") else inherited)
                elif token[1] == "}":
                    if table_kinds:
                        table_kinds.pop()
                elif token[0] == "string":
                    value = luau_literal_value(token)
                    match = RBX_ASSET_ID.fullmatch(value) if value else None
                    if match:
                        by_span[(token[2], token[3])] = (
                            match.group(1),
                            table_kinds[-1] if table_kinds else ASSET_TEXTURE,
                        )

    spans = [
        (start, end, asset_id, kind)
        for (start, end), (asset_id, kind) in sorted(by_span.items())
    ]
    if spans:
        opts.script_image_occurrences[inst] = spans
        for _, _, asset_id, kind in spans:
            yield asset_id, kind


def export_script_images(opts, out_path):
    """Export image and sound payloads used by static Luau asset references."""
    if not opts.script_image_occurrences:
        return
    root = Path(out_path).resolve().parent
    requested = {
        (asset_id, kind)
        for spans in opts.script_image_occurrences.values()
        for _, _, asset_id, kind in spans
    }
    for asset_id, kind in sorted(requested):
        result = opts.resolved_assets.get((asset_id, kind))
        if result is None or isinstance(result, Exception):
            continue
        payload, ext = result
        valid_extensions = {
            ASSET_TEXTURE: (".png", ".jpg", ".webp", ".gif"),
            ASSET_AUDIO: (".ogg", ".wav", ".mp3", ".flac"),
        }
        if ext not in valid_extensions.get(kind, ()):
            continue
        asset_hash = content_id(payload)
        if opts.embed_script_images:
            previous = opts.embedded_assets.get(asset_hash)
            if previous is not None:
                if previous[1] != kind or previous[2] != payload:
                    raise ValueError("script asset hash collision / incompatible kind")
            else:
                if len(opts.embedded_assets) + len(opts.mesh_assets) >= MAX_ASSET_COUNT:
                    raise ValueError("too many embedded assets")
                if opts.embedded_asset_bytes + len(payload) > MAX_ASSET_TOTAL_BYTES:
                    raise ValueError("embedded assets exceed the KINE asset budget")
                opts.embedded_assets[asset_hash] = (
                    f"rbxassetid://{asset_id}{ext}", kind, payload
                )
                opts.embedded_asset_bytes += len(payload)
            opts.script_image_uris[(asset_id, kind)] = f"kineasset://{asset_hash}"
            continue

        folder = "sounds" if kind == ASSET_AUDIO else "images"
        asset_dir = root / "assets" / "roblox" / folder
        filename = f"{asset_id}-{asset_hash}{ext}"
        asset_dir.mkdir(parents=True, exist_ok=True)
        dest = asset_dir / filename
        if dest.exists():
            if dest.read_bytes() != payload:
                raise ValueError("existing exported asset does not match its content hash: " + str(dest))
        else:
            import tempfile
            fd, temp = tempfile.mkstemp(prefix=".porter-", dir=asset_dir)
            try:
                with os.fdopen(fd, "wb") as file:
                    file.write(payload)
                    file.flush()
                    os.fsync(file.fileno())
                os.replace(temp, dest)
            finally:
                if os.path.exists(temp):
                    os.unlink(temp)
        opts.script_image_uris[(asset_id, kind)] = f"project://assets/roblox/{folder}/{filename}"
    opts.stats["script_image_files"] = len(opts.script_image_uris)


def rewrite_instance_script_images(inst, opts):
    spans = opts.script_image_occurrences.get(inst)
    if not spans:
        return
    raw = encoded_string_bytes(inst.props.get("Source"))
    if raw is None:
        return
    source = raw.decode("utf-8")
    converted = sum(
        (asset_id, kind) in opts.script_image_uris
        for _, _, asset_id, kind in spans
    )
    if converted:
        inst.props["Source"] = enc_string(
            rewrite_luau_image_literals(source, spans, opts.script_image_uris)
        )
        opts.stats["script_image_references"] += converted


def iter_retained_instances(root, opts):
    stack = [root]
    while stack:
        inst = stack.pop()
                                                                           
                                                                              
                                                                           
        if inst.cls == "DataModel" and inst.ref < 0:
            yield inst
            stack.extend(reversed(inst.children))
            continue
        if inst.cls in opts.drop_classes:
            continue
        if opts.kine_version < 8 and inst.cls in REFERENCE_PROPERTIES_REQUIRE_V8:
            continue
        if opts.allowed_classes is not None and inst.cls not in opts.allowed_classes:
            continue
        yield inst
        stack.extend(reversed(inst.children))


def iter_asset_properties(inst, opts):
    for key, value in inst.props.items():
        kind = asset_property_kind(inst.cls, key)
        if kind is None:
            continue
        if key in opts.drop_props or (inst.cls + "." + key) in opts.drop_props:
            continue
        raw = encoded_string_bytes(value)
        if raw is None:
            continue
        match = RBX_ASSET_ID.fullmatch(raw.decode("utf-8", "replace").strip())
        if match:
            yield key, value, match.group(1), kind


def prefetch_assets(root, opts):
    if not opts.download_assets or opts.kine_version < 3:
        return
    refs = {}
    for inst in iter_retained_instances(root, opts):
        for key, value, asset_id, kind in iter_asset_properties(inst, opts):
            refs.setdefault((asset_id, kind), (inst.cls, key))
        for asset_id, kind in iter_script_image_references(inst, opts):
            refs.setdefault((asset_id, kind), (inst.cls, "Source.Asset"))
    if not refs:
        return
    print(f"Fetching {len(refs)} unique Roblox assets ({opts.asset_workers} workers)...", flush=True)
    failures = []
    with ThreadPoolExecutor(max_workers=opts.asset_workers) as pool:
        futures = {pool.submit(resolve_asset, opts.downloader, asset_id, kind): (asset_id, kind)
                   for asset_id, kind in refs}
        report_interval = max(1, len(futures) // 10)
        for done, future in enumerate(as_completed(futures), 1):
            asset_id, kind = futures[future]
            try:
                opts.resolved_assets[(asset_id, kind)] = future.result()
            except (ValueError, OSError, struct.error, IndexError) as exc:
                opts.resolved_assets[(asset_id, kind)] = exc
                failures.append((asset_id, kind, str(exc)))
            if done == len(futures) or done % report_interval == 0:
                print(f"  Assets: {done}/{len(futures)} processed", flush=True)
    for asset_id, kind, error in failures[:12]:
        cls, prop = refs[(asset_id, kind)]
        print(f"  warning: {cls}.{prop} rbxassetid://{asset_id} not embedded: {error}", file=sys.stderr)
    if len(failures) > 12:
        print(f"  warning: {len(failures) - 12} additional unique assets failed", file=sys.stderr)
    opts.stats["asset_failures"] = len(failures)


def embed_downloaded_assets(inst, opts):
    if not opts.download_assets or opts.kine_version < 3:
        return
    for key, value, asset_id, kind in iter_asset_properties(inst, opts):
        result = opts.resolved_assets.get((asset_id, kind))
        if result is None or isinstance(result, Exception):
            continue                                                         
        data, ext = result
        if len(data) > MAX_ASSET_BYTES:
            raise ValueError("resolved asset exceeds the KINE per-asset size limit")
        asset_key = content_id(data)
        if asset_key in opts.mesh_assets:
            if opts.mesh_assets[asset_key] != data or kind != ASSET_MESH:
                raise ValueError("asset hash collision with embedded CSG mesh")
        elif asset_key in opts.embedded_assets:
            previous = opts.embedded_assets[asset_key]
            if previous[2] != data or previous[1] != kind:
                raise ValueError("asset hash collision / incompatible asset kind")
        else:
            if len(opts.embedded_assets) + len(opts.mesh_assets) >= MAX_ASSET_COUNT:
                raise ValueError("KINE asset count limit exceeded")
            new_total = opts.embedded_asset_bytes + len(data)
            if new_total + sum(map(len, opts.mesh_assets.values())) > MAX_ASSET_TOTAL_BYTES:
                raise ValueError("KINE embedded asset size limit exceeded")
            authored = "rbxassetid://" + asset_id
            opts.embedded_assets[asset_key] = (authored + ext, kind, data)
            opts.embedded_asset_bytes = new_total
        inst.props[key] = enc_string(f"kineasset://{asset_key}")
        opts.stats["downloaded_assets"] += 1
        dprint(opts, f"embed {inst.cls}.{key}: rbxassetid://{asset_id} -> {asset_key}")


                                                                             
              
                                                                             
def read_chunks(data):
    if data[:8] != b"<roblox!":
        if data.lstrip()[:8] == b"<roblox ":
            raise ValueError("this is an XML .rbxmx file; only the binary format is supported")
        raise ValueError("not a Roblox binary file")
    if data[8:14] != b"\x89\xff\r\n\x1a\n":
        raise ValueError("corrupt header")
    pos = 32
    while pos + 16 <= len(data):
        name = data[pos:pos + 4]
        clen, ulen = struct.unpack_from("<II", data, pos + 4)
        pos += 16
        if clen == 0:
            body = data[pos:pos + ulen]
            pos += ulen
        else:
            body = decompress(data[pos:pos + clen], ulen)
            pos += clen
        yield name, body
        if name == b"END\x00":
            return
PART_OPERATIONS = {"UnionOperation", "NegateOperation", "IntersectOperation"}
CSG_MESH_PROPERTIES = {"MeshData", "MeshData2", "ChildData2"}
CSG_BAKE_SHAPES = {"Ball": 0, "Block": 1, "Cylinder": 2}
CSG_BAKE_TOOL_NAMES = ("kine-csg-bake", "kine-csg-bake.exe")
CSG_XOR_KEY = bytes.fromhex("562e6e583120300434690c770c015e001a6037691d522b074f24596553047a")
def decode_csg_mesh(payload):
    """Read indexed geometry and authored vertex attributes from a Roblox CSGMDL."""
    if not payload.startswith(b"CSGMDL") and payload[:6] == b"\x15\x7d\x29\x15\x75\x6c":
                                                                   
                                       
        header = bytes(value ^ CSG_XOR_KEY[i] for i, value in enumerate(payload[:10]))
        if header[6:10] == b"\x05\0\0\0":
            payload = header + payload[10:]
        else:
            payload = bytes(value ^ CSG_XOR_KEY[i % len(CSG_XOR_KEY)]
                            for i, value in enumerate(payload))
    b = Buf(payload)
    if b.take(6) != b"CSGMDL":
        raise ValueError("missing CSGMDL mesh header")
    version = b.u32()
    if version in (2, 3, 4):
        b.take(32)
        vertex_count, stride = b.u32(), b.u32()
        if stride != 84:
            raise ValueError(f"unsupported CSGMDL vertex size {stride}")
        records = list(struct.iter_unpack("<6f8x2f44x", b.take(vertex_count * stride)))
        vertices = [record[:3] for record in records]
        normals = [record[3:6] for record in records]
        uvs = [record[6:8] for record in records]
        index_count = b.u32()
        indices = struct.unpack(f"<{index_count}I", b.take(index_count * 4))
    elif version == 5:
        count = lambda: struct.unpack("<H", b.take(2))[0]
        vertices = list(struct.iter_unpack("<3f", b.take(count() * 12)))
        normal_count = count()
        packed_normals = b.take(b.u32())
        normals = []
        if normal_count == len(vertices) and len(packed_normals) == normal_count * 6:
                                                                 
            normals = [tuple((((value + 1) & 0xFFFF) - 32768) / 32767 for value in record)
                       for record in struct.iter_unpack("<3H", packed_normals)]
        b.take(count() * 4)          
        b.take(count())                                                     
        uvs = list(struct.iter_unpack("<2f", b.take(count() * 8)))
        count()
        b.take(b.u32())                   
        index_count = b.u32()
        encoded = iter(b.take(b.u32()))
        indices = []
        current = 0
        for _ in range(index_count):
            first = next(encoded, None)
            if first is None:
                raise ValueError("truncated CSGMDL index stream")
            if first < 64:
                delta = first
            elif first < 128:
                delta = first - 128
            else:
                hi, lo = next(encoded, None), next(encoded, None)
                if hi is None or lo is None:
                    raise ValueError("truncated CSGMDL index delta")
                delta = ((first - 128) << 16) | (hi << 8) | lo
            current = (current + delta) & 0x7FFFFF
            indices.append(current)
        marker_count = b.u8()
        markers = struct.unpack(f"<{marker_count}I", b.take(marker_count * 4))
        if len(markers) < 2 or list(markers) != sorted(markers) or markers[-1] > len(indices):
            raise ValueError("invalid CSGMDL face ranges")
        indices = indices[markers[0]:markers[1]]
    else:
        raise ValueError(f"unsupported CSGMDL version {version}")
    if not vertices or not indices or len(indices) % 3 or max(indices) >= len(vertices):
        raise ValueError("invalid CSGMDL triangles")
    if any(not math.isfinite(value) for vertex in vertices for value in vertex):
        raise ValueError("nonfinite CSGMDL vertex")
    if len(normals) != len(vertices) or any(not all(map(math.isfinite, normal)) for normal in normals):
        normals = []
    if len(uvs) != len(vertices) or any(not all(map(math.isfinite, uv)) for uv in uvs):
        uvs = []
    return vertices, indices, normals, uvs
def csg_bake_tool():
    configured = os.environ.get("KINEMIUM_CSG_BAKE", "").strip()
    if configured:
        return configured if os.path.isfile(configured) else None
    build = Path(__file__).resolve().parents[1] / "build"
    for name in CSG_BAKE_TOOL_NAMES:
        candidate = build / name
        if candidate.is_file():
            return str(candidate)
    return None
def csg_tree_node(inst):
    props = inst.props
    size = props.get("Size") or props.get("size")
    node = {"class": inst.cls, "shape": 1, "size": [1.0, 1.0, 1.0],
            "cframe": [0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1], "children": []}
    if size and size[0] == TAG_VECTOR3:
        node["size"] = list(struct.unpack("<3f", size[1:13]))
    cframe = props.get("CFrame")
    if cframe and cframe[0] == TAG_USERDATA and struct.unpack("<H", cframe[1:3])[0] == DT_CFRAME:
        node["cframe"] = list(struct.unpack("<12f", cframe[3:51]))
    shape = props.get("Shape")
    if shape and shape[0] == TAG_ENUM:
        length, offset = 0, 1
        shift = 0
        while True:
            byte = shape[offset]
            offset += 1
            length |= (byte & 0x7F) << shift
            shift += 7
            if byte < 0x80:
                break
        value = struct.unpack("<q", shape[offset + length:offset + length + 8])[0]
        names = {v: k for k, v in ENGINE_ENUMS.get("PartType", {}).items()}
        name = names.get(value)
        if name not in CSG_BAKE_SHAPES:
            raise ValueError("solid operand shape %r cannot be baked" % name)
        node["shape"] = CSG_BAKE_SHAPES[name]
    child_data = props.get("ChildData2")
    sources = parse_rbxm(child_data, Options()) if child_data else []
    for child in sources + inst.children:
        if child.cls in PART_OPERATIONS or child.cls in ("Part", "Seat", "SpawnLocation"):
            node["children"].append(csg_tree_node(child))
    return node
def bake_csg_child_data(inst, child_data):
    tool = csg_bake_tool()
    if tool is None:
        return None, "build the CSG baker with `just csg-bake` or set KINEMIUM_CSG_BAKE"
    import subprocess
    import tempfile
    root = Inst(inst.cls, -1)
    root.props["ChildData2"] = child_data
    try:
        tree = csg_tree_node(root)
    except (ValueError, struct.error, IndexError) as e:
        return None, str(e)
    with tempfile.TemporaryDirectory(prefix="kine-csg-") as stage:
        tree_path = os.path.join(stage, "tree.json")
        obj_path = os.path.join(stage, "solid.obj")
        with open(tree_path, "w") as f:
            json.dump(tree, f)
        result = subprocess.run([tool, tree_path, obj_path], capture_output=True, text=True, timeout=120)
        if result.returncode != 0:
            return None, (result.stderr or result.stdout).strip() or "the CSG baker failed"
        info = json.loads(result.stdout)
        with open(obj_path) as f:
            text = f.read()
    half = [value * 0.5 for value in info["size"]]
    r = info["rotation"]
    rotation = ((r[0], r[1], r[2]), (r[3], r[4], r[5]), (r[6], r[7], r[8]))
    def rotate(vector):
        return tuple(sum(rotation[row][col] * vector[col] for col in range(3)) for row in range(3))
    positions, normals, indices = [], [], []
    for line in text.splitlines():
        parts = line.split()
        if not parts:
            continue
        if parts[0] == "v":
            positions.append(rotate([float(parts[axis + 1]) * half[axis] for axis in range(3)]))
        elif parts[0] == "vn":
            normals.append(rotate([float(value) / max(h, 1e-9) for value, h in zip(parts[1:4], half)]))
        elif parts[0] == "f":
            indices.extend(int(corner.split("/")[0]) - 1 for corner in parts[1:4])
    if not positions or not indices:
        return None, "the CSG baker produced an empty mesh"
    return (positions, indices, normals, []), None
def import_csg_mesh(inst, opts):
    payload = inst.props.pop("MeshData2", None) or inst.props.get("MeshData")
    child_data = inst.props.get("ChildData2")
    for prop in ("MeshData", "ChildData", "ChildData2", "PhysicsData", "PhysicalConfigData",
                 "AeroMeshData", "SolidMeshHolder", "InitialSize", "AssetId"):
        inst.props.pop(prop, None)
    if inst.cls == "NegateOperation" and not payload:
        return
    if opts.kine_version < 3 and (payload or child_data):
        raise ValueError("importing unions requires KINE version 3 or newer")
    if payload:
        vertices, indices, normals, uvs = decode_csg_mesh(payload)
    elif child_data:
        mesh, problem = bake_csg_child_data(inst, child_data)
        if mesh is None:
            print(f"warning: {inst.name!r}: union has no embedded mesh and could not be rebuilt from its parts: {problem}", file=sys.stderr)
            return
        vertices, indices, normals, uvs = mesh
        opts.stats["baked_unions"] = opts.stats.get("baked_unions", 0) + 1
    else:
        print(f"warning: {inst.name!r}: union has no embedded mesh", file=sys.stderr)
        return
    axes = tuple(zip(*vertices))
    minima = tuple(map(min, axes))
    maxima = tuple(map(max, axes))
    centers = [(low + high) * 0.5 for low, high in zip(minima, maxima)]
    halves = [(high - low) * 0.5 for low, high in zip(minima, maxima)]
    obj = []
    for vertex in vertices:
        point = [(value - center) / half if half > 0 else 0
                 for value, center, half in zip(vertex, centers, halves)]
        obj.append("v {:.9g} {:.9g} {:.9g}\n".format(*point))
                                                                    
                                                                             
    normalized = []
    for normal in normals:
        scaled = tuple(value * half for value, half in zip(normal, halves))
        length = math.hypot(*scaled)
        if length == 0:
            normalized = []
            break
        normalized.append(tuple(value / length for value in scaled))
    for normal in normalized:
        obj.append("vn {:.9g} {:.9g} {:.9g}\n".format(*normal))
    for uv in uvs:
        obj.append("vt {:.9g} {:.9g}\n".format(*uv))
    corners = []
    for i in range(1, len(vertices) + 1):
        if normalized:
            corners.append(f"{i}/{i}/{i}" if uvs else f"{i}//{i}")
        else:
            corners.append(f"{i}/{i}" if uvs else str(i))
    for i in range(0, len(indices), 3):
        obj.append("f {} {} {}\n".format(*(corners[index] for index in indices[i:i + 3])))
    data = "".join(obj).encode("ascii")
    key = 14695981039346656037
    for byte in data:
        key = ((key ^ byte) * 1099511628211) & 0xFFFFFFFFFFFFFFFF
    key = f"{((key ^ len(data)) * 1099511628211) & 0xFFFFFFFFFFFFFFFF:016x}"
    if key in opts.mesh_assets and opts.mesh_assets[key] != data:
        raise ValueError("embedded mesh hash collision")
    opts.mesh_assets[key] = data
    inst.props["MeshId"] = enc_string(f"kineasset://{key}")
    opts.stats["imported_unions"] += 1
def parse_rbxm(data, opts):
    classes = {}                              
    insts = {}
    unmapped_enum = opts.stats["unmapped_enums"]
    unsupported = opts.stats["unsupported_types"]
    parents = []
    shared_strings = []
    for name, body in read_chunks(data):
        b = Buf(body)
        if name == b"SSTR":
            b.u32()
            for _ in range(b.u32()):
                b.take(16)
                shared_strings.append(b.string())
        elif name == b"INST":
            cid = b.u32()
            cname = b.string().decode("utf-8", "replace")
            fmt = b.u8()
            count = b.u32()
            refs = b.refs(count)
            services = [False] * count
            if fmt == 1:
                services = [x != 0 for x in b.take(count)]
            classes[cid] = (cname, refs)
            for r, s in zip(refs, services):
                inst = Inst(opts.aliases.get(cname, cname), r, s)
                if inst.cls == "Part" and cname in PRIMITIVE_SHAPES:
                    inst.props["Shape"] = enc_enum("PartType", PRIMITIVE_SHAPES[cname])
                insts[r] = inst
        elif name == b"PROP":
            cid = b.u32()
            pname = b.string().decode("utf-8", "replace")
            t = b.u8()
            if cid not in classes:
                continue
            cname, refs = classes[cid]
            ref_property = REFERENCE_PROPERTIES.get(cname, {}).get(pname)
            if t == 0x13 and ref_property:
                if opts.kine_version >= 8:
                    for ref, target in zip(refs, b.refs(len(refs))):
                        insts[ref].props[ref_property] = target
                continue
            if cname in PART_OPERATIONS and pname in CSG_MESH_PROPERTIES:
                values = ([shared_strings[index] for index in b.raw_u32s(len(refs))]
                          if t == 0x1C else [b.string() for _ in refs] if t == 1 else None)
                if values is not None:
                    for ref, value in zip(refs, values):
                        insts[ref].props[pname] = value
                    continue
            key = ("Shape" if pname == "shape" and cname in {"Part", "Seat", "VehicleSeat"}
                   else PROP_RENAMES.get(pname, pname))
            if t == 0x22:
                key = CONTENT_URI_ALIASES.get(cname, {}).get(pname)
                if key is None:
                    unsupported[t] = unsupported.get(t, 0) + 1
                    continue
            qualified = cname + "." + pname
            enum_name = (opts.enum_overrides.get(qualified) or opts.enum_overrides.get(pname)
                         or opts.enum_overrides.get(key)
                         or SERIALIZED_ENUM_ALIASES.get(qualified)
                         or schema_enum_for(cname, pname)
                         or opts.enum_map.get(qualified)
                         or opts.enum_map.get(pname)
                         or opts.enum_map.get(key))
            if t == 0x12 and ENGINE_ENUMS and enum_name not in ENGINE_ENUMS:
                enum_name = None
            try:
                if t == 0x12 and qualified == "Workspace.FluidForces":
                                                                                       
                                                                                     
                    vals = [("b", value == 1) if value in (0, 1) else None
                            for value in b.raw_u32s(len(refs))]
                else:
                    vals = decode_prop(t, b, len(refs), enum_name)
            except (ValueError, struct.error, IndexError) as e:
                print("  warning: %s.%s (type %#x) failed to decode: %s" % (cname, pname, t, e), file=sys.stderr)
                continue
            if vals is None:
                if t == 0x12 and enum_name is None:
                    unmapped_enum.add(cname + "." + pname)
                elif t != 0x12:
                    unsupported[t] = unsupported.get(t, 0) + 1
                continue
            for ref, v in zip(refs, vals):
                if v is None:
                    if t == 0x12:
                        opts.stats["unmapped_enum_items"].add(qualified)
                    continue
                inst = insts[ref]
                tag, val = v
                if tag == "s":
                    if pname == "Name":
                        inst.name = val
                    elif pname == "AttributesSerialize":
                        kept = []
                        for key_bytes, value_bytes in parse_attributes(val):
                            if attribute_name_is_valid(key_bytes):
                                kept.append((key_bytes, value_bytes))
                            else:
                                opts.stats["dropped_attributes"] += 1
                                dprint(
                                    opts,
                                    "drop attribute %r of %s %r: name the engine rejects"
                                    % (key_bytes.decode("utf-8", "replace"), inst.cls, inst.name),
                                )
                        inst.attrs = kept
                    elif pname == "Tags" and not val:
                        pass
                    else:
                        inst.props[key] = enc_string(val)
                elif tag == "b":
                    if pname == "Archivable":
                        inst.archivable = val
                    else:
                        inst.props[key] = enc_bool(val)
                else:
                    inst.props[key] = val
        elif name == b"PRNT":
            b.u8()
            count = b.u32()
            children = b.refs(count)
            pars = b.refs(count)
            parents = list(zip(children, pars))
    for child, par in parents:
        c = insts.get(child)
        if c is None:
            continue
        p = insts.get(par)
        if p is not None:
            c.parent = p
            p.children.append(c)
                                                                          
    for inst in insts.values():
        if "Color" in inst.props and "BrickColor" in inst.props:
            del inst.props["BrickColor"]
        if inst.cls == "ScreenGui":
            inst.props["RenderOnTop"] = enc_bool(True)
    roots = [i for i in insts.values() if i.parent is None]
    roots.sort(key=lambda i: i.ref)
    return roots
                                                                             
              
                                                                             
_uid_index = [0]
def keep(inst, opts):
    if opts.kine_version < 8 and inst.cls in REFERENCE_PROPERTIES_REQUIRE_V8:
        record_drop(opts, inst, "instance references require KINE version 8")
        return False
    if inst.cls in opts.drop_classes:
        record_drop(opts, inst, "drop-class")
        return False
    if opts.allowed_classes is not None and inst.cls not in opts.allowed_classes:
        record_drop(opts, inst, "class not in allowed list")
        return False
    dprint(opts, "keep  %s %r subtree=%d" % (inst.cls, inst.name, subtree_size(inst)))
    return True
def encode_instance(inst, opts, out, indices, references):
    if inst.cls in PART_OPERATIONS:
        import_csg_mesh(inst, opts)
    kids = [child for child in inst.children if keep(child, opts)]
    embed_downloaded_assets(inst, opts)
    rewrite_instance_script_images(inst, opts)
    opts.stats["kept_instances"] += 1
    if inst.ref >= 0:
        indices[inst.ref] = opts.stats["kept_instances"]
    if inst.is_service:
        opts.stats["services"].append(inst.name.decode("utf-8", "replace") if isinstance(inst.name, bytes) else inst.name)
    props = [(k, v) for k, v in inst.props.items() if k not in opts.drop_props and (inst.cls + "." + k) not in opts.drop_props]
    _uid_index[0] += 1
    out += kstr(inst.cls)
    out += kstr(inst.name)
    out.append(1 if inst.archivable else 0)
    out += struct.pack("<qII", random.getrandbits(63), int(time.time()) & 0xFFFFFFFF, _uid_index[0])
    out += struct.pack("<I", len(props))
    for key, value in props:
        out += kstr(key)
        if isinstance(value, int):
            out.append(TAG_INSTANCE_REF)
            references.append((len(out), value))
            out += b"\0" * 4
        else:
            out += value
            if opts.kine_version >= 5 and value[:3] == bytes((TAG_USERDATA, DT_FONT, 0)):
                out.append(0)
    out += struct.pack("<I", len(inst.attrs))
    for k, v in inst.attrs:
        out += kstr(k) + v
    out += struct.pack("<I", len(kids))
    for child in kids:
        encode_instance(child, opts, out, indices, references)
def build_root(roots, opts, root_name):
    dprint(opts, "roots found in source: %d" % len(roots))
    for r in roots:
        dprint(opts, "  root class=%s name=%r is_service=%s subtree=%d" % (r.cls, r.name, r.is_service, subtree_size(r)))
    roots = [r for r in roots if keep(r, opts)]
    if len(roots) == 1 and not roots[0].is_service:
        dprint(opts, "root is a single non-service %s, using it directly" % roots[0].cls)
        return roots[0]
    wrapper = Inst("DataModel" if any(r.is_service for r in roots) else opts.root_class, -1)
    wrapper.name = root_name
    wrapper.children = roots
    dprint(opts, "root is DataModel wrapper with %d service children" % len(roots))
    return wrapper
def write_kine(root, opts):
    tree, indices, references = bytearray(), {}, []
    encode_instance(root, opts, tree, indices, references)
    for offset, ref in references:
        struct.pack_into("<I", tree, offset, indices.get(ref, 0))
    out = bytearray(KINE_MAGIC)
    out.append(opts.kine_version)
    if opts.kine_version >= 3:
        out += struct.pack("<I", len(opts.mesh_assets) + len(opts.embedded_assets))
        for key, mesh in opts.mesh_assets.items():
            out += kstr(key) + kstr(key + ".obj") + bytes([ASSET_MESH]) + kstr(mesh)
        for key, (original_path, kind, payload) in opts.embedded_assets.items():
            out += kstr(key) + kstr(original_path) + bytes([kind]) + kstr(payload)
    out += tree
    if opts.kine_version >= 4:
        out.append(0)              
    return bytes(out), opts.stats["kept_instances"]
def prioritize_plugin_script(root, script_path, source_file=""):
    if not script_path:
        if source_file:
            raise ValueError("--plugin-entry-source requires --plugin-entry-script")
        return
    parts = [part for part in script_path.replace("\\", "/").split("/") if part]
    root_name = root.name.decode("utf-8", "replace") if isinstance(root.name, bytes) else root.name
    if parts and parts[0] == root_name:
        parts = parts[1:]
    current = root
    for part in parts:
        matches = [
            child for child in current.children
            if (child.name.decode("utf-8", "replace")
                if isinstance(child.name, bytes) else child.name) == part
        ]
        if len(matches) != 1:
            raise ValueError("plugin entrypoint not found or ambiguous: " + script_path)
        match = matches[0]
        current.children.remove(match)
        current.children.insert(0, match)
        current = match
    if current.cls not in ("Script", "LocalScript"):
        raise ValueError("plugin entrypoint must be a runnable Script or LocalScript: " + script_path)
    if source_file:
        source = Path(source_file).read_text(encoding="utf-8")
        if not source.strip():
            raise ValueError("plugin entry source must not be empty")
        current.props["Source"] = enc_string(source)


def override_script_sources(root, overrides):
    for script_path, source_file in overrides.items():
        parts = [part for part in script_path.replace("\\", "/").split("/") if part]
        root_name = root.name.decode("utf-8", "replace") if isinstance(root.name, bytes) else root.name
        if parts and parts[0] == root_name:
            parts = parts[1:]
        current = root
        for part in parts:
            matches = [
                node for node in current.children
                if (node.name.decode("utf-8", "replace")
                    if isinstance(node.name, bytes) else node.name) == part
            ]
            if len(matches) != 1:
                raise ValueError("script source override not found or ambiguous: " + script_path)
            current = matches[0]
        if current.cls not in ("Script", "LocalScript", "ModuleScript"):
            raise ValueError("source override requires a Script or ModuleScript: " + script_path)
        source = Path(source_file).read_text(encoding="utf-8")
        if not source.strip():
            raise ValueError("source override must not be empty: " + source_file)
        current.props["Source"] = enc_string(source)


def convert(path, out_path, opts):
    with open(path, "rb") as f:
        data = f.read()
    opts.stats["kept_instances"] = 0
    opts.stats["dropped_instances"] = 0
    opts.stats["dropped_attributes"] = 0
    opts.stats["services"] = []
    opts.stats["imported_unions"] = 0
    opts.mesh_assets.clear()
    opts.embedded_assets.clear()
    opts.resolved_assets.clear()
    opts.script_image_occurrences.clear()
    opts.script_image_uris.clear()
    opts.embedded_asset_bytes = 0
    opts.stats["downloaded_assets"] = 0
    opts.stats["asset_failures"] = 0
    opts.stats["script_image_files"] = 0
    opts.stats["script_image_references"] = 0
    roots = parse_rbxm(data, opts)
    stem = os.path.splitext(os.path.basename(path))[0]
    root = build_root(roots, opts, stem)
    prioritize_plugin_script(root, opts.plugin_entry_script, opts.plugin_entry_source)
    override_script_sources(root, opts.source_overrides)
    prefetch_assets(root, opts)
    export_script_images(opts, out_path)
    blob, count = write_kine(root, opts)
    with open(out_path, "wb") as f:
        f.write(blob)
    print("%s -> %s  (%d instances, %d bytes, %d unions)" %
          (path, out_path, count, len(blob), opts.stats["imported_unions"]))
    if opts.debug or opts.download_assets or opts.summary:
        print_summary(opts)
def print_summary(opts):
    s = opts.stats
    print("kept instances: %d" % (s["kept_instances"]))
    print("dropped instances: %d" % s["dropped_instances"])
    print("imported unions: %d (%d unique meshes)" % (s["imported_unions"], len(opts.mesh_assets)))
    print("embedded Roblox asset properties: %d (%d unique payloads), failed unique IDs: %d" % (s["downloaded_assets"], len(opts.embedded_assets), s["asset_failures"]))
    print("Luau image/sound references converted: %d (%d %s)" %
          (s["script_image_references"], s["script_image_files"],
           "embedded script assets" if opts.embed_script_images else "project asset files"))
    print("services written: %s" % (", ".join(s["services"]) if s["services"] else "(none)"))
    print("dropped attributes: %d" % s["dropped_attributes"])
def main():
    ap = argparse.ArgumentParser(description="Convert Roblox .rbxm/.rbxl to Kinemium .kine")
    ap.add_argument("inputs", nargs="+", help=".rbxm/.rbxl files or directories")
    ap.add_argument("-o", "--output", help="output file (single input) or directory")
    ap.add_argument("--kine-version", type=int, choices=(2, 3, 4, 8), default=8)
    ap.add_argument("--root-class", default="Model", help="wrapper class when the file has several top-level instances")
    ap.add_argument("--plugin-entry-script", default="", help="prioritize a Script path for the Kinemium package plugin runner")
    ap.add_argument("--plugin-entry-source", default="", help="Luau compatibility entrypoint to replace the selected Script source")
    ap.add_argument("--script-source-override", action="append", default=[], metavar="PATH=FILE",
                    help="replace a specific Script/ModuleScript source during conversion; repeatable")
    ap.add_argument("--embed-script-images", action="store_true",
                    help="embed image and sound literals in the .kine asset table, for portable plugin packages")
    ap.add_argument("--classes-file", help="replace the built-in class list with this file (one class name per line)")
    ap.add_argument("--allow-class", action="append", default=[], help="add a class to the allowed list; repeatable")
    ap.add_argument("--alias", action="append", default=[], help="Old=New class substitution, e.g. WedgePart=Part; repeatable")
    ap.add_argument("--no-class-filter", action="store_true", help="keep every class (the loader fails on unknown ones)")
    ap.add_argument("--debug", action="store_true", help="print per-instance keep/drop decisions and a summary")
    ap.add_argument("--summary", action="store_true", help="print conversion counts without per-instance debug output")
    ap.add_argument("--no-download-assets", action="store_true", help="preserve rbxassetid:// references in properties and Luau scripts (default: download, embed properties, export script images beside .kine)")
    ap.add_argument("--asset-timeout", type=float, default=8.0, help="timeout per Roblox network request (default 8s)")
    ap.add_argument("--asset-retries", type=int, default=1, help="retry transient network errors (default 1)")
    ap.add_argument("--asset-workers", type=int, default=4, help="parallel asset download workers (default 4)")
    ap.add_argument("--asset-cache-dir", help="optional directory for persistent, credential-free raw asset byte cache")
    ap.add_argument("--drop-class", action="append", default=[], help="class to remove (with subtree); repeatable")
    ap.add_argument("--drop-prop", action="append", default=[], help="property or Class.Property to remove; repeatable")
    ap.add_argument("--enum-values", help="JSON {\"Material\": {\"Plastic\": 1, ...}} giving Kinemium's item values, so enums are converted by name")
    ap.add_argument("--enum-map", help="JSON file mapping Prop or Class.Prop to an enum type name")
    args = ap.parse_args()
    opts = Options()
    opts.kine_version = args.kine_version
    opts.root_class = args.root_class
    opts.plugin_entry_script = args.plugin_entry_script
    opts.plugin_entry_source = args.plugin_entry_source
    opts.embed_script_images = args.embed_script_images
    for mapping in args.script_source_override:
        script_path, separator, filename = mapping.partition("=")
        if not separator or not script_path or not filename:
            ap.error("--script-source-override requires PATH=FILE")
        opts.source_overrides[script_path] = filename
    opts.debug = args.debug
    opts.summary = args.summary
    opts.download_assets = not args.no_download_assets and opts.kine_version >= 3
    opts.asset_workers = max(1, min(args.asset_workers, 16))
    if args.kine_version == 2 and not args.no_download_assets:
        print("warning: KINE v2 has no asset table; preserving rbxassetid:// references", file=sys.stderr)
    opts.downloader = RobloxDownloader(
        api_key=os.environ.get("ROBLOX_API_KEY", "").strip(),
        cookie=os.environ.get("ROBLOSECURITY", "").strip(),
        timeout=max(1.0, args.asset_timeout),
        retries=max(0, min(args.asset_retries, 5)),
        cache_dir=args.asset_cache_dir,
    )
    if opts.download_assets and not opts.downloader.api_key and not opts.downloader.cookie:
        print("warning: no Roblox credentials supplied; asset delivery commonly requires "
              "ROBLOX_API_KEY or ROBLOSECURITY environment variable", file=sys.stderr)
    opts.drop_classes = set(args.drop_class)
    opts.drop_props |= set(args.drop_prop)
    if args.classes_file:
        with open(args.classes_file) as f:
            opts.allowed_classes = {l.strip() for l in f if l.strip() and not l.startswith("#")}
    for a in args.alias:
        old, _, new = a.partition("=")
        opts.aliases[old] = new
    if args.no_class_filter:
        opts.allowed_classes = None
    elif opts.allowed_classes is not None:
        opts.allowed_classes.update(args.allow_class)
    if args.enum_map:
        with open(args.enum_map) as f:
            opts.enum_overrides.update(json.load(f))
    if args.enum_values:
        with open(args.enum_values) as f:
            build_enum_remap(json.load(f))
    files = []
    for p in args.inputs:
        if os.path.isdir(p):
            for fn in sorted(os.listdir(p)):
                if fn.lower().endswith((".rbxm", ".rbxl")):
                    files.append(os.path.join(p, fn))
        else:
            files.append(p)
    if not files:
        sys.exit("no input files")
    single_file_out = args.output and len(files) == 1 and not args.output.endswith(("/", "\\")) and not os.path.isdir(args.output)
    if args.output and not single_file_out:
        os.makedirs(args.output, exist_ok=True)
    failures = 0
    for f in files:
        if single_file_out:
            out = args.output
        else:
            name = os.path.splitext(os.path.basename(f))[0] + ".kine"
            out = os.path.join(args.output or os.path.dirname(f) or ".", name)
        try:
            convert(f, out, opts)
        except (ValueError, OSError, struct.error, IndexError) as e:
            failures += 1
            print("FAILED %s: %s" % (f, e), file=sys.stderr)
    s = opts.stats
    if s["dropped_classes"]:
        print("dropped classes: " + ", ".join("%s x%d" % kv for kv in sorted(s["dropped_classes"].items())))
    if s["unmapped_enums"]:
        print("dropped enum properties with no enum name (use --enum-map): " + ", ".join(sorted(s["unmapped_enums"])))
    if s["unmapped_enum_items"]:
        print("skipped enum values with no compatible item: " + ", ".join(sorted(s["unmapped_enum_items"])))
    if s["unsupported_types"]:
        print("skipped properties of unsupported types: " + ", ".join("%#x x%d" % kv for kv in sorted(s["unsupported_types"].items())))
    sys.exit(1 if failures else 0)
if __name__ == "__main__":
    main()
