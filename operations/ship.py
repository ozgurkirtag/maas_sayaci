"""Promote only an emulator-tested bundle, without canceling another review."""
import hashlib, os, sys
from pathlib import Path
sys.path.insert(0, ".github/scripts")
from play import call

version, raw = next(s for s in Path("pubspec.yaml").read_text().splitlines()
                    if s.startswith("version: ")).split()[1].split("+")
code = int(raw)
priority = int(os.environ["UPDATE_PRIORITY"])
if priority not in (2,4,5):
    raise ValueError("Invalid update priority")
aab = Path("signed/app-release.aab").read_bytes()
digest = hashlib.sha256(aab).hexdigest()
if digest != os.environ["VERIFIED_SHA"]:
    raise ValueError("Bundle changed")
edit = "/" + call("", "POST", {})["id"]
committed = False
try:
    path = edit + "/tracks/production"
    previous, = call(path)["releases"]
    if previous["status"] != "completed" or previous["versionCodes"] != [str(code-1)]:
        raise RuntimeError("Unexpected current production")
    result = call(edit+"/bundles?uploadType=media","POST",aab,True)
    if int(result["versionCode"]) != code or result["sha256"].lower() != digest:
        raise ValueError("Unexpected Play artifact")
    release = {"versionCodes":[raw],"status":"completed","name":version,
               "inAppUpdatePriority":priority,
               "releaseNotes":[{"language":"tr-TR","text":"Uygulama açılışında Google Play üzerinden uyumlu güncellemeler kontrol edilir."},
                               {"language":"en-US","text":"The app now checks Google Play for compatible updates at startup."}]}
    response = call(path,"PUT",{"track":"production","releases":[release]})
    if response["releases"][0].get("inAppUpdatePriority") != priority:
        raise ValueError("Priority mismatch")
    call(edit+":validate","POST",{})
    call(edit+":commit?changesInReviewBehavior=ERROR_IF_IN_REVIEW","POST",{})
    committed = True
    print("Verified production commit",version,code,priority,digest)
finally:
    if not committed:
        call(edit,"DELETE")
