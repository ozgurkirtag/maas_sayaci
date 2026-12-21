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
def live():
    rows=[(r['releaseLifecycleState'],[int(x['versionCode']) for x in r.get('activeArtifacts',[])]) for r in call('/tracks/production/releases')['releases']]
    print('production',rows,flush=True)
    # A pending review is not evidence of a compatible live release.
    published=[codes for state,codes in rows if state=='RELEASE_LIFECYCLE_STATE_PUBLISHED']
    if published not in ([[13]], [[14]]):
        raise RuntimeError('Unexpected production')
    if any(code < 13 for _,versions in rows for code in versions):
        raise RuntimeError('Old production artifact detected')
live()
path='/appRecoveries'
def actions(code):
    return [a for a in call(path+'?versionCode='+str(code)).get('recoveryActions',[]) if a['status']!='RECOVERY_STATUS_CANCELED']
codes=[3, 5, 9, 10, 11, 12]
target={'versionList':{'versionCodes':list(map(str,codes))},'allUsers':{'isAllUsersRequested':True}}
def verify(a):
    print('status',a['appRecoveryId'],a['status'],a['targeting'],flush=True)
    if sorted(map(int,a['targeting']['versionList']['versionCodes']))!=codes or a['targeting']['allUsers']!=target['allUsers']:
        raise ValueError('Check target')
    return a
recovery,=actions(codes[-1])
if recovery['appRecoveryId']!='4752674962118720507':raise RuntimeError('Unexpected recovery')
verify(recovery)
if os.environ['MODE']=='inspect':raise SystemExit()
for attempt in range(31):
    if recovery['status']=='RECOVERY_STATUS_ACTIVE':break
    if recovery['status']=='RECOVERY_STATUS_DRAFT':
        live()
        call(path+'/'+recovery['appRecoveryId']+':deploy',{})
        time.sleep(10)
        result,=actions(codes[-1])
        verify(result)
        if result['status']!='RECOVERY_STATUS_ACTIVE':raise RuntimeError('Verify deployment later')
        break
    if recovery['status']!='RECOVERY_STATUS_GENERATION_IN_PROGRESS':raise RuntimeError('Check generation')
    time.sleep(120)
    result,=actions(codes[-1])
    if result['appRecoveryId']!=recovery['appRecoveryId']:raise RuntimeError('Unexpected ID')
    recovery=verify(result)
else: raise RuntimeError('Generation pending')
