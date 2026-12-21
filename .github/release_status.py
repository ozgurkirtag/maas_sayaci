import os,json,time
from urllib.request import Request,urlopen
from urllib.error import HTTPError
root='https://androidpublisher.googleapis.com/androidpublisher/v3/applications/com.kirtagapps.maassayaci2'
def call(path,body=None,method=None):
    for wait in (0,20,40,60):
        time.sleep(wait)
        try:
            with urlopen(Request(root+path,None if body is None else json.dumps(body).encode(),method=method,headers={'Authorization':'Bearer '+os.environ['TOKEN'],'Content-Type':'application/json'}),timeout=60) as r:
                return json.loads(r.read() or '{}')
        except HTTPError as e:
            print(path,e.code,json.loads(e.read())['error']['message'][:380],flush=True)
            if body is not None or wait==60 or e.code not in (403,429,500,503):raise

for t in ('production','internal'):
    for release in call('/tracks/'+t+'/releases').get('releases',[]):
        artifacts=[a['versionCode'] for a in release.get('activeArtifacts',[])]
        print('TRACK',t,release.get('releaseLifecycleState'),artifacts,flush=True)
for recovery in call('/appRecoveries?versionCode=12').get('recoveryActions',[]):
    print('PROMPT',recovery['status'],recovery['targeting'])
