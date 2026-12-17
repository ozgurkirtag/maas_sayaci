"""Set only the Android manifest properties used by the Salary release."""
from pathlib import Path
import xml.etree.ElementTree as ET

namespace = "http://schemas.android.com/apk/res/android"
ET.register_namespace("android", namespace)
android = "{" + namespace + "}"
path = Path("android/app/src/main/AndroidManifest.xml")
tree = ET.parse(path)
root = tree.getroot()
application = root.find("application")
assert application is not None
application.set(android + "label", "Maaş Asistanı")
application.set(android + "allowBackup", "false")
for permission in ("INTERNET", "POST_NOTIFICATIONS", "RECEIVE_BOOT_COMPLETED"):
    name = "android.permission." + permission
    if not any(node.get(android + "name") == name for node in root.findall("uses-permission")):
        root.insert(0, ET.Element("uses-permission", {android + "name": name}))
ads_metadata = next((x for x in application.findall("meta-data")
                     if x.get(android + "name") == "com.google.android.gms.ads.APPLICATION_ID"), None)
if ads_metadata is None:
    ads_metadata = ET.SubElement(application, "meta-data", {android + "name": "com.google.android.gms.ads.APPLICATION_ID"})
ads_metadata.set(android + "value", "ca-app-pub-7094485651472008~1952328186")
if not any(x.get(android + "name") == ".Reminder" for x in application.findall("receiver")):
    receiver = ET.SubElement(application, "receiver", {android + "name": ".Reminder", android + "exported": "false"})
    intent = ET.SubElement(receiver, "intent-filter")
    ET.SubElement(intent, "action", {android + "name": "android.intent.action.BOOT_COMPLETED"})
ET.indent(tree)
tree.write(path, encoding="utf-8", xml_declaration=True)
