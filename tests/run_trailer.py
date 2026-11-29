"""Check the trailer place in Studio: the cast mines in every scene and every shot keeps its subject in view.

    python tests/run_trailer.py <path to the Studio executable>
"""

import argparse
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
TESTS = ROOT / "tests"
sys.path.insert(0, str(TESTS))
sys.path.insert(0, str(ROOT / "trailer"))

from build import make_project  # noqa: E402  (trailer/build.py)
from run_play import studio_results  # noqa: E402

MARKER = "TRAILER_RESULT"


def test_project(folder):
    project = make_project()
    tree = project["tree"]

    def absolute(node):
        if isinstance(node, dict):
            for key, child in node.items():
                if key == "$path":
                    node[key] = str((ROOT / "trailer" / child).resolve())
                else:
                    absolute(child)

    absolute(tree)
    tree["ReplicatedStorage"].setdefault("$attributes", {}).update(
        MuteTestMusic=True, MiningTestMode="Trailer", MiningTestRun=folder.name
    )
    tree["ServerScriptService"]["Server"].setdefault("$attributes", {})["StudioMineSeed"] = 74109
    tree["ServerScriptService"]["TrailerCheck"] = {"$path": str(TESTS / "trailer" / "Driver.server.luau")}
    tree["StarterPlayer"]["StarterPlayerScripts"]["TrailerCheck"] = {
        "$path": str(TESTS / "trailer" / "Check.client.luau")
    }
    path = folder / "Trailer.project.json"
    path.write_text(json.dumps(project), encoding="utf-8")
    return path


def run(studio, folder):
    project = test_project(folder)
    place = folder / "Trailer.rbxlx"
    log = folder / "Trailer.log"
    subprocess.run(["rojo", "build", project, "-o", place], check=True)
    startup = None
    if sys.platform == "win32":
        startup = subprocess.STARTUPINFO()
        startup.dwFlags |= subprocess.STARTF_USESHOWWINDOW
        startup.wShowWindow = subprocess.SW_HIDE
    started = time.time()
    subprocess.run(
        [
            studio, "--task", "RunScript", "--localPlaceFile", place,
            "--runScriptFile", TESTS / "Trailer.spec.luau", "--outputFile", log,
            "--quitAfterExecution",
        ],
        check=True,
        startupinfo=startup,
        timeout=420,
    )
    output = log.read_text(encoding="utf-8", errors="replace") if log.exists() else ""
    results = [line for line in output.splitlines() if line.startswith(MARKER + " ")]
    if not results:
        results = studio_results(folder, MARKER, started)
    if not results or any(not line.startswith(MARKER + " PASS ") for line in results):
        raise RuntimeError("The trailer place failed in Studio.\n" + "\n".join(results) + "\n" + output[-6000:])
    print(results[-1], flush=True)


if __name__ == "__main__":
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("studio", type=Path, help="path to the Studio executable")
    studio = args.parse_args().studio.resolve(strict=True)
    with tempfile.TemporaryDirectory(prefix="endless-mining-trailer-") as temp:
        run(studio, Path(temp))
