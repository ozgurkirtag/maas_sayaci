"""Promote the exact signed internal hotfix to production without changing other tracks."""
from play import call

VERSION = "13"
SHA256 = "9f914f8691591fbe9de0cc5b0fce65bf42b4937b58032d2d27c160b3d238208f"
edit = "/" + call("", "POST", {})["id"]
committed = False
try:
    main = call(edit + "/tracks/production")["releases"]
    internal = call(edit + "/tracks/internal")["releases"]
    assert len(main) == 1 and main[0]["status"] == "completed" and main[0]["versionCodes"] == ["12"], main
    assert any(r["status"] == "completed" and r["versionCodes"] == [VERSION] for r in internal), internal
    artifact = next(b for b in call(edit + "/bundles")["bundles"] if str(b["versionCode"]) == VERSION)
    assert artifact["sha256"] == SHA256, "Play bundle digest mismatch"
    release = {
        "name": "1.4.1 (13)",
        "status": "completed",
        "versionCodes": [VERSION],
        "releaseNotes": [{"language": "tr-TR", "text": "Uygulamanın açılışta kapanmasına neden olan sorun giderildi. Uygulama simgesi ve açılış ekranı yenilendi. Kayıtlı bütçe ve maaş bilgileri korunur."}],
    }
    call(edit + "/tracks/production", "PUT", {"track": "production", "releases": [release]})
    call(edit + ":validate", "POST", {})
    call(edit + ":commit?changesInReviewBehavior=ERROR_IF_IN_REVIEW", "POST", {})
    committed = True
    print("CHECK production committed 13", SHA256)
finally:
    if not committed:
        call(edit, "DELETE")
