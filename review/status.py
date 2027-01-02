# מתקן את הסימון "צריך חשבון" ומדווח על מצב הבדיקה. לא משחרר לחנות.
import os, sys, time, jwt, requests
APP, BUILD = '6855440450', '3'
B = 'https://api.appstoreconnect.apple.com/v1/'
def note(m, k='notice'): print(f'::{k}::{m}')
def api(m, path, body=None):
    t = jwt.encode({'iss': os.environ['ISSUER'], 'iat': int(time.time()), 'exp': int(time.time()) + 600, 'aud': 'appstoreconnect-v1'},
                   os.environ['KEY_P8'], algorithm='ES256', headers={'kid': os.environ['KEY_ID']})
    r = requests.request(m, B + path, json=body, headers={'Authorization': 'Bearer ' + t}, timeout=60)
    if r.status_code >= 300:
        for e in (r.json().get('errors', []) if r.text else []):
            note(f"{m} {path.split('?')[0]} {r.status_code} {e.get('code')} {e.get('detail')}", 'error')
            for k, a in ((e.get('meta') or {}).get('associatedErrors') or {}).items():
                for x in a: note(f"{k.split('/')[2] if k.count('/') > 1 else k}: {x.get('detail')}", 'error')
        sys.exit(1)
    return r.json() if r.text else {}
v = [v for v in api('GET', f'apps/{APP}/appStoreVersions?filter[platform]=IOS&limit=10')['data'] if v['attributes']['versionString'] == '1.0'][0]
d = api('GET', f"appStoreVersions/{v['id']}/appStoreReviewDetail")['data']
a = d['attributes']
if a.get('demoAccountRequired'):  # הכניסה לא חובה, ויש רק קוד במייל
    a = api('PATCH', f"appStoreReviewDetails/{d['id']}", {'data': {'type': 'appStoreReviewDetails', 'id': d['id'], 'attributes': {'demoAccountRequired': False}}})['data']['attributes']
note(f"sign-in required: {a.get('demoAccountRequired')}, has account name: {bool(a.get('demoAccountName'))}, notes: {len(a.get('notes') or '')}")
note(f"state: {v['attributes']['appStoreState']}, release: {v['attributes']['releaseType']}")
b = api('GET', f'builds?filter[app]={APP}&filter[version]={BUILD}&filter[preReleaseVersion.platform]=IOS&limit=1')['data'][0]
bd = api('GET', f"builds/{b['id']}/buildBetaDetail")['data']['attributes']
gs = api('GET', f'apps/{APP}/betaGroups')['data']
note(f"testflight build {BUILD}: {bd.get('internalBuildState')}, auto notify: {bd.get('autoNotifyEnabled')}, groups: {[(g['attributes'].get('isInternalGroup'), g['attributes'].get('hasAccessToAllBuilds')) for g in gs]}")
m = [x for x in api('GET', f'apps/{APP}/appStoreVersions?filter[platform]=MAC_OS&limit=10')['data'] if x['attributes']['versionString'] == '1.0'][0]
note(f"mac state: {m['attributes']['appStoreState']}, release: {m['attributes']['releaseType']}")
