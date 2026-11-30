"""Editor Python (FF7R2UProj): import the steps page's pictures as Texture2D assets, set like the game's billboards.

Run with UE4Editor-Cmd End.uproject -run=pythonscript -script=<copy of this file, no spaces in its path> and
FF7R_TEXTURE_SPEC=<texture-spec.json from tools/make_billboards.py>. Logs `FF7R_TEXTURE RESULT=<json>`.
Based on the create-rebirth-mod skill's import_texture.py, plus mip generation (the game's billboards have one mip).
"""
import json
import os

import unreal


def import_one(spec):
    folder, name = spec["gamePath"].rsplit("/", 1)
    task = unreal.AssetImportTask()
    task.set_editor_property("filename", spec["source"])
    task.set_editor_property("destination_path", folder)
    task.set_editor_property("destination_name", name)
    task.set_editor_property("replace_existing", True)
    task.set_editor_property("automated", True)
    task.set_editor_property("save", False)
    unreal.AssetToolsHelpers.get_asset_tools().import_asset_tasks([task])
    tex = unreal.load_asset(spec["gamePath"])
    if not isinstance(tex, unreal.Texture2D):
        return {"ok": False, "gamePath": spec["gamePath"], "error": "import produced %r" % (tex,)}
    tex.set_editor_property("srgb", bool(spec.get("srgb", True)))
    tex.set_editor_property("compression_settings",
                            getattr(unreal.TextureCompressionSettings, spec.get("compression", "TC_DEFAULT")))
    tex.set_editor_property("lod_group", getattr(unreal.TextureGroup, spec.get("lodGroup", "TEXTUREGROUP_UI")))
    tex.set_editor_property("compression_no_alpha", bool(spec.get("noAlpha", False)))
    if spec.get("mipGen"):
        tex.set_editor_property("mip_gen_settings", getattr(unreal.TextureMipGenSettings, spec["mipGen"]))
    unreal.EditorAssetLibrary.save_asset(spec["gamePath"], only_if_is_dirty=False)
    return {"ok": True, "gamePath": spec["gamePath"], "size": [tex.blueprint_get_size_x(), tex.blueprint_get_size_y()]}


def main():
    with open(os.environ["FF7R_TEXTURE_SPEC"], encoding="utf-8-sig") as f:
        spec = json.load(f)
    items = spec["textures"] if "textures" in spec else [spec]
    results = [import_one(t) for t in items]
    bad = [r for r in results if not r["ok"]]
    return {"ok": not bad, "count": len(results), "failed": bad[:5]}


try:
    RESULT = main()
except Exception as e:
    RESULT = {"ok": False, "error": "%s: %s" % (type(e).__name__, e)}
unreal.log("FF7R_TEXTURE RESULT=" + json.dumps(RESULT))
