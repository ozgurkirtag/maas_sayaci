import os,json,time
from urllib.request import Request,urlopen
from urllib.error import HTTPError
root='https://androidpublisher.googleapis.com/androidpublisher/v3/applications/com.kirtagapps.maassayaci2'
def call(path,body=None):
    for wait in (0,5,15):
        time.sleep(wait)
        try:
            with urlopen(Request(root+path,None if body is None else json.dumps(body).encode(),headers={'Authorization':'Bearer '+os.environ['TOKEN'],'Content-Type':'application/json'}),timeout=60) as r:
                return json.loads(r.read() or '{}')
        except HTTPError as e:
            print(path,e.code,json.loads(e.read())['error']['message'][:380],flush=True)
            if body is not None or wait==15 or e.code not in (403,429,500,503):raise
def live():
    rows=[(r['releaseLifecycleState'],[int(x['versionCode']) for x in r.get('activeArtifacts',[])]) for r in call('/tracks/production/releases')['releases']]
    print('production',rows,flush=True)
    if rows!=[('RELEASE_LIFECYCLE_STATE_PUBLISHED',[13])]:raise RuntimeError('Unexpected production')
live()
path='/appRecoveries'
def actions(code):
    return [a for a in call(path+'?versionCode='+str(code)).get('recoveryActions',[]) if a['status']!='RECOVERY_STATUS_CANCELED']
target={'versionRange':{'versionCodeStart':'1','versionCodeEnd':str(13-1)},'allUsers':{'isAllUsersRequested':True}}
for code in range(13-1,0,-1):
    found=actions(code)
    if found:
        for a in found:print('existing',a['status'],a['targeting'])
        raise SystemExit('Existing recovery, inspect before proceeding')
if os.environ['MODE']=='deploy':
    draft=call(path,{'targeting':target,'remoteInAppUpdate':{'isRemoteInAppUpdateRequested':True}})
    print('draft',draft['appRecoveryId'],draft['status'],draft.get('targeting'),flush=True)
    if draft['targeting']!=target or draft['status']!='RECOVERY_STATUS_DRAFT':raise ValueError('Check target')
    live()
    call(path+'/'+draft['appRecoveryId']+':deploy',{})
    for a in actions(13-1):print('result',a['status'],a['targeting'])
