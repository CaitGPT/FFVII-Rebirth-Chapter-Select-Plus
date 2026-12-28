"""Build the Chapter Select Plus release zip, laid out so a player extracts it into the game folder.

    python tools/make_release.py --version 1.1.0 --core <Story Steps core> --pak <core>/build/pak/Package
        [--dll build/native/ChapterSelectPlus.mod.dll] [--starter <mod base>/build/starter/d3d9.dll] [--out build/release]

The zip holds, from Git-tracked files only (both repos must be clean, so the zip matches a commit):
  End/Binaries/Win64/d3d9.dll                         the Rebirth mod base's starter, the same file in each of our mods
  End/Mods/ChapterSelectPlus/                         the mod, with ChapterSelectPlus.mod.dll
  End/Mods/StoryStepsCore/                            the shared Story Steps core
  End/Content/Paks/~mods/StoryStepsCore_P.*           the core's pak
  End/Content/Paks/~mods/ChapterSelectPlus_P.*        the steps page's pictures (tools/Build-Billboards.ps1)
  README-ChapterSelectPlus.txt                        install, uninstall (a name of its own: our zips go into the same folder)
The pak and the DLLs are the exact files tested in the game (pass the same ones); the zip's manifest lists every
file's SHA-256 and both commits. Game files never enter the repository; the pak is our own build of our rows."""
import argparse
import hashlib
import subprocess
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MODS = "End/Mods"
PAKS = "End/Content/Paks/~mods"

README = """Chapter Select Plus {version}
FINAL FANTASY VII REBIRTH (PC) - restart the story from a step inside a chapter, not only from its start.

Install
1. Close the game.
2. Extract this zip into the game's folder (the one that holds "End"), keeping the folders.
   It adds End\\Binaries\\Win64\\d3d9.dll, which starts the mod with the game, End\\Mods\\ChapterSelectPlus,
   End\\Mods\\StoryStepsCore and, in End\\Content\\Paks\\~mods, StoryStepsCore_P and ChapterSelectPlus_P
   (.pak / .ucas / .utoc each). Nothing else is needed; UE4SS and mods that use it can stay.
3. On Linux or Steam Deck (Proton), set the Steam launch option WINEDLLOVERRIDES="d3d9=n,b" %command%
4. Updating from 1.0.5 or older: start the game. A message says that the old version is switched off now. Close the
   game and start it again; this start takes over your settings. Then you can delete ChapterSelectPlus and
   StoryStepsCore in End\\Binaries\\Win64\\ue4ss\\Mods. If they stay, they do nothing.
5. If Chapter Select lists every step in one long list, the mod isn't running: check the files above.
   Don't start a step from that list.

Use
- Main menu > Chapter Select. Confirm (pad A, Enter, a click) on a chapter opens its steps; Back (pad B, Esc)
  returns to the 14 chapters. Y / Tab also open and close the steps page.
- A chapter's steps open once you hold all of its manuscripts (the ones its bosses give on Hard). Until then the
  chapter works as in the vanilla game.
- Confirm on a step asks the game's usual questions and starts there. The first row, the chapter's own name,
  starts the chapter as vanilla does.
- Like vanilla Chapter Select, the change is permanent: your save carries on from that step with your levels,
  gear and items. Save to a spare slot first if you want to come back.
- The messages follow the game's text language (Options > Language Text & Audio): English or Japanese.
  language=en or language=ja in ChapterSelectPlus\\settings.txt chooses one.

Switching it off
- With reLink 2.1 or later: Options > Mods. It counts from the next start. Switch off the mod's two pak entries with it.
  An older reLink doesn't stop the mod.

Known issue
- If a step doesn't load correctly (the party, the story or where you stand looks wrong), choose the same step
  again from Chapter Select.

Uninstall
Close the game and delete the two folders in End\\Mods and the six StoryStepsCore_P and ChapterSelectPlus_P files.
Delete End\\Binaries\\Win64\\d3d9.dll too, unless another folder in End\\Mods has a file ending in .mod.dll.

{steps} story steps are offered, each tested in the game. Built and tested by an AI coding agent (Claude,
Anthropic), directed by a human, the director. Open source: MIT licence.
"""


def sha(p: Path) -> str:
    return hashlib.sha256(p.read_bytes()).hexdigest()


def git(repo: Path, *args: str) -> str:
    return subprocess.run(["git", "-C", str(repo), *args], capture_output=True, text=True, check=True).stdout


def tracked(repo: Path, folder: str) -> list[Path]:
    if git(repo, "status", "--porcelain", "--", folder).strip():
        raise SystemExit(f"{repo}: {folder} has uncommitted changes; commit first so the zip matches a commit")
    return [repo / f for f in git(repo, "ls-files", "--", folder).split("\n") if f]


def main() -> None:
    p = argparse.ArgumentParser()
    p.add_argument("--version", required=True)
    p.add_argument("--core", type=Path, default=ROOT.parent / "FFVII-Rebirth-Story-Steps")
    p.add_argument("--pak", type=Path)
    p.add_argument("--pictures", type=Path, default=Path(r"D:\FF7RebirthModding\Analysis\csp-billboards\out2\pak"),
                   help="ChapterSelectPlus_P (tools/Build-Billboards.ps1): the steps page's pictures")
    p.add_argument("--dll", type=Path, default=ROOT / "build" / "native" / "ChapterSelectPlus.mod.dll")
    p.add_argument("--starter", type=Path,
                   default=ROOT.parent / "FFVII-Rebirth-Mod-Base/build/starter/d3d9.dll")
    p.add_argument("--out", type=Path, default=ROOT / "build" / "release")
    a = p.parse_args()
    pak = a.pak or a.core / "build" / "pak" / "Package"

    files: list[tuple[Path, str]] = []
    for f in tracked(ROOT, "ChapterSelectPlus"):
        files.append((f, f"{MODS}/{f.relative_to(ROOT).as_posix()}"))
    files.append((a.dll, f"{MODS}/ChapterSelectPlus/ChapterSelectPlus.mod.dll"))
    files.append((a.dll.with_name("ChapterSelectPlus-reLink.dll"), f"{MODS}/ChapterSelectPlus/ChapterSelectPlus-reLink.dll"))
    files.append((a.starter, "End/Binaries/Win64/d3d9.dll"))
    for f in tracked(a.core, "StoryStepsCore"):
        files.append((f, f"{MODS}/{f.relative_to(a.core).as_posix()}"))
    for ext in (".pak", ".ucas", ".utoc"):
        files.append((pak / f"StoryStepsCore_P{ext}", f"{PAKS}/StoryStepsCore_P{ext}"))
        files.append((a.pictures / f"ChapterSelectPlus_P{ext}", f"{PAKS}/ChapterSelectPlus_P{ext}"))
    for name in ("ChapterSelectPlus_P", "StoryStepsCore_P"):   # their names in reLink
        files.append((ROOT / "package" / PAKS / f"{name}.reFramework.json", f"{PAKS}/{name}.reFramework.json"))

    files.append((a.starter.parents[2] / "third_party/lua/LICENSE", f"{MODS}/ChapterSelectPlus/licences/Lua.txt"))
    files.append((ROOT / "LICENSE", f"{MODS}/ChapterSelectPlus/LICENSE.txt"))

    steps = sum(1 for line in (ROOT / "ChapterSelectPlus" / "steps.tsv").read_text(encoding="utf-8").splitlines()
                if line.startswith("Chapt_") and "\tvetted\t" in line)
    manifest = [f"Chapter Select Plus {a.version}",
                f"chapter-select-plus {git(ROOT, 'rev-parse', 'HEAD').strip()}",
                f"story-steps-core {git(a.core, 'rev-parse', 'HEAD').strip()}", ""]
    manifest += [f"{sha(src)}  {arc}" for src, arc in files]

    a.out.mkdir(parents=True, exist_ok=True)
    out = a.out / f"ChapterSelectPlus-v{a.version}.zip"
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        for src, arc in files:
            z.write(src, arc)
        z.writestr("README-ChapterSelectPlus.txt", README.format(version=a.version, steps=steps).replace("\n", "\r\n"))
        z.writestr("MANIFEST-ChapterSelectPlus.txt", "\r\n".join(manifest) + "\r\n")
    print(f"{out}\n{sha(out)}  {len(files) + 2} files, {steps} steps")
    print("\n".join(manifest[:3]))


if __name__ == "__main__":
    main()
