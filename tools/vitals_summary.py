"""Privately inspect Play reports and emit only health per app to Actions logs."""
from datetime import datetime, timedelta, timezone
import json
import os
from urllib.error import HTTPError
from urllib.parse import urlencode
from urllib.request import Request, urlopen

PACKAGES = (
    "com.kirtagapps.maassayaci2",
    "com.kirtagapps.muslimone",
    "com.kirtagapps.tensecrush",
)
now = datetime.now(timezone.utc).replace(minute=0, second=0, microsecond=0)
start = now - timedelta(days=1)

def fields(prefix, date):
    return {f"interval.{prefix}.{part}": (date.hour if part == "hours" else getattr(date, part))
            for part in ("year", "month", "day", "hours")}

failed = False
for package in PACKAGES:
    arguments = {"pageSize": 25, **fields("startTime", start), **fields("endTime", now)}
    try:
        while True:
            endpoint = f"https://playdeveloperreporting.googleapis.com/v1beta1/apps/{package}/errorReports:search"
            request = Request(endpoint + "?" + urlencode(arguments),
                              headers={"Authorization": "Bearer " + os.environ["TOKEN"]})
            with urlopen(request, timeout=30) as response:
                data = json.load(response)
            if any(r.get("type") == "CRASH" for r in data.get("errorReports", [])):
                print("VITAL", package, "CRASH_REVIEW_REQUIRED")
                failed = True
                break
            page = data.get("nextPageToken")
            if not page:
                print("VITAL", package, "NO_CRASH_IN_REPORTED_WINDOW")
                break
            arguments["pageToken"] = page
    except HTTPError as error:
        print("VITAL", package, "QUERY_FAILED", error.code)
        failed = True

raise SystemExit(int(failed))
