"""Build the trailer place: the game plus the trailer's cast and camera director.

    python trailer/build.py

writes trailer/trailer.project.json (the game's default.project.json with the trailer's two modules
added, so it never falls behind the game's own project) and builds build/Trailer.rbxl from it.
The game's own place is built from default.project.json and never contains any of this.
"""

import json
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[1]
HERE = Path(__file__).resolve().parent


def make_project():
    project = json.loads((ROOT / "default.project.json").read_text(encoding="utf-8"))
    project["name"] = "EndlessMiningTrailer"
    tree = project["tree"]

    def from_here(node):
        # The game's paths are written from the repository root. This file lives one folder down.
        if isinstance(node, dict):
            for key, child in node.items():
                if key == "$path":
                    node[key] = "../" + child
                else:
                    from_here(child)

    from_here(tree)
    tree["ServerScriptService"]["Server"]["TrailerStage"] = {"$path": "server"}
    tree["StarterPlayer"]["StarterPlayerScripts"]["Client"]["TrailerStage"] = {"$path": "client"}
    # The scenes were staged in the plain mine, before the big caves (src/shared/Caves.luau): the
    # trailer's mine keeps them shut.
    tree["ReplicatedStorage"].setdefault("$attributes", {})["TestCaves"] = False
    return project


def write_project():
    path = HERE / "trailer.project.json"
    path.write_text(json.dumps(make_project(), indent=2) + "\n", encoding="utf-8")
    return path


if __name__ == "__main__":
    project = write_project()
    place = ROOT / "build" / "Trailer.rbxl"
    place.parent.mkdir(exist_ok=True)
    subprocess.run(["rojo", "build", str(project), "-o", str(place)], check=True)
    print(f"Built {place.relative_to(ROOT)}", file=sys.stderr)
