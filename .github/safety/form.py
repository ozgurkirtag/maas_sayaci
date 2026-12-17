"""Build a complete Google Play CSV, independent of app build and production."""
import csv
import hashlib
import io
import json
import os
from pathlib import Path
from urllib.request import Request, urlopen
from urllib.error import HTTPError

HERE = Path(__file__).resolve().parent
FORM = HERE / 'salary.csv'
PACKAGE = 'com.kirtagapps.maassayaci2'
ENDPOINT = f'https://androidpublisher.googleapis.com/androidpublisher/v3/applications/{PACKAGE}/dataSafety'
ADS = ('ADVERTISING', 'ANALYTICS', 'FRAUD_PREVENTION_SECURITY')
USAGE = {
    'APPROX_LOCATION': ADS,
    'CRASH_LOGS': ADS,
    'PERFORMANCE_DIAGNOSTICS': ADS,
    'USER_INTERACTION': ADS,
    'DEVICE_ID': ADS,
    'USER_ACCOUNT': ADS,
}


def generate():
    with (HERE / 'template.csv').open(newline='', encoding='utf-8') as f:
        header, *rows = csv.reader(f)
    answers = {
        ('PSL_DATA_COLLECTION_COLLECTS_PERSONAL_DATA', ''): 'true',
        ('PSL_DATA_COLLECTION_ENCRYPTED_IN_TRANSIT', ''): 'true',
        ('PSL_SUPPORTED_ACCOUNT_CREATION_METHODS', 'PSL_ACM_NONE'): 'true',
        ('PSL_HAS_OUTSIDE_APP_ACCOUNTS', ''): 'false',
        ('PSL_SUPPORT_DATA_DELETION_BY_USER', 'DATA_DELETION_NO'): 'true',
    }
    if len(rows) != 782 or len({(r[0], r[1]) for r in rows}) != len(rows):
        raise ValueError('Unexpected template')
    types = {r[1]: r[0] for r in rows if r[0].startswith('PSL_DATA_TYPES_')}
    for name, purposes in USAGE.items():
        key = 'PSL_' + name
        answers[types[key], key] = 'true'
        prefix = 'PSL_DATA_USAGE_RESPONSES:' + key + ':'
        for direction in ('COLLECTED', 'SHARED'):
            answers[prefix + 'PSL_DATA_USAGE_COLLECTION_AND_SHARING',
                    'PSL_DATA_USAGE_ONLY_' + direction] = 'true'
        answers[prefix + 'PSL_DATA_USAGE_EPHEMERAL', ''] = 'false'
        control = 'REQUIRED'
        answers[prefix + 'DATA_USAGE_USER_CONTROL', 'PSL_DATA_USAGE_USER_CONTROL_' + control] = 'true'
        for purpose in purposes:
            for direction in ('COLLECTION', 'SHARING'):
                answers[prefix + 'DATA_USAGE_' + direction + '_PURPOSE', 'PSL_' + purpose] = 'true'
    out = io.StringIO(newline='')
    writer = csv.writer(out)
    writer.writerow(header)
    for row in rows:
        if len(row) != 5 or row[2]:
            raise ValueError('Invalid blank template')
        row[2] = answers.pop((row[0], row[1]), '')
        writer.writerow(row)
    if answers:
        raise ValueError('Missing machine-readable form fields')
    return out.getvalue().encode()


def validate():
    data = generate()
    if data != FORM.read_bytes():
        raise ValueError('Form differs from audited responses')
    return hashlib.sha256(data).hexdigest()


def submit(approval):
    digest = validate()
    if approval != 'dataSafety ' + digest:
        raise ValueError('Approval must identify the exact reviewed file')
    payload = json.dumps({'safetyLabels': generate().decode()}).encode()
    request = Request(ENDPOINT, data=payload, method='POST', headers={
        'Authorization': 'Bearer ' + os.environ['PLAY_TOKEN'], 'Content-Type': 'application/json'})
    try:
        with urlopen(request, timeout=60) as r:
            print('applications.dataSafety HTTP', r.status)
    except HTTPError as exc:
        message = json.loads(exc.read() or b'{}').get('error', {}).get('message', '')
        raise RuntimeError(f'Google Play HTTP {exc.code}: {message[:300]}') from None


if __name__ == '__main__':
    mode = os.getenv('SAFETY_MODE', 'check')
    if mode == 'generate':
        FORM.write_bytes(generate())
    print('CSV SHA-256', validate())
    if mode == 'submit':
        submit(os.environ['APPROVAL'])
