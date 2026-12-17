"""Synthetic finance fixture for Android emulator upgrades only."""
from datetime import date
import json
import xml.etree.ElementTree as ET

now = date.today()
m = now.year * 12 + now.month - 1
root = ET.Element("map")

def string(key, value):
    ET.SubElement(root, "string", {"name": f"flutter.{key}"}).text = value

prefix = "VGhpcyBpcyB0aGUgcHJlZml4IGZvciBEb3VibGUu"
string("monthlySalary", f"{prefix}35000.25")
string("goalName", "Demo Eski Hedef")
string("goalAmount", f"{prefix}25000.50")
ET.SubElement(root, "long", {"name": "flutter.payday", "value": "15"})
string("monthlyBudget.v1", json.dumps({
    "bills": [
        {"name":"Demo elektrik","category":"Elektrik","start":m,"count":0,"day":3,"cents":150000,"paid":[m],"amounts":{}},
        {"name":"Demo taksit","category":"Kredi","start":m,"count":4,"day":19,"cents":250000,"paid":[],"amounts":{}}
    ],
    "income": {str(m): 3500000},
    "extra": {f"{m}-Prim":150000},
    "goals": {"Demo tatil":[800000,225000]}
}))
ET.ElementTree(root).write("evidence/test-fixture.xml", encoding="utf-8", xml_declaration=True)
