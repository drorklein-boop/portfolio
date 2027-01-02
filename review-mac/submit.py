# Mac: בוחר את הבנייה ושומר הסבר לבודק. ומגיש לבדיקה. השחרור ידני.
import os, sys, time, jwt, requests
APP, BUILD = '6855440450', '2'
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
vs = [v for v in api('GET', f'apps/{APP}/appStoreVersions?filter[platform]=MAC_OS&limit=10')['data'] if v['attributes'].get('appStoreState') == 'PREPARE_FOR_SUBMISSION']
if len(vs) != 1: note(f'expected one Mac version in preparation, found {len(vs)}', 'error'); sys.exit(1)
v = vs[0]
if v['attributes'].get('releaseType') != 'MANUAL': note(f"release type is {v['attributes'].get('releaseType')}, not manual", 'error'); sys.exit(1)
for _ in range(60):
    bs = api('GET', f'builds?filter[app]={APP}&filter[version]={BUILD}&filter[preReleaseVersion.platform]=MAC_OS&limit=5')['data']
    st = bs[0]['attributes']['processingState'] if bs else 'not there yet'
    if st in ('VALID', 'FAILED', 'INVALID'): break
    time.sleep(30)
if st != 'VALID': note(f'build {BUILD}: {st}', 'error'); sys.exit(1)
api('PATCH', f"appStoreVersions/{v['id']}/relationships/build", {'data': {'type': 'builds', 'id': bs[0]['id']}})
note(f'build {BUILD} selected')
ios = [x for x in api('GET', f'apps/{APP}/appStoreVersions?filter[platform]=IOS&limit=10')['data'] if x['attributes']['versionString'] == '1.0'][0]
c = api('GET', f"appStoreVersions/{ios['id']}/appStoreReviewDetail")['data']['attributes']
text = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'notes.txt'), encoding='utf-8').read().strip()
at = {k: c[k] for k in ('contactFirstName', 'contactLastName', 'contactPhone', 'contactEmail') if c.get(k)}
at.update(notes=text, demoAccountRequired=False)
d = api('GET', f"appStoreVersions/{v['id']}/appStoreReviewDetail").get('data')
if d: api('PATCH', f"appStoreReviewDetails/{d['id']}", {'data': {'type': 'appStoreReviewDetails', 'id': d['id'], 'attributes': at}})
else: api('POST', 'appStoreReviewDetails', {'data': {'type': 'appStoreReviewDetails', 'attributes': at, 'relationships': {'appStoreVersion': {'data': {'type': 'appStoreVersions', 'id': v['id']}}}}})
bd = api('GET', f"builds/{bs[0]['id']}/buildBetaDetail")['data']['attributes']
note(f"notes saved, TestFlight: {bd.get('internalBuildState')}, state: {v['attributes']['appStoreState']}")
old = [x for x in api('GET', f'reviewSubmissions?filter[app]={APP}&filter[platform]=MAC_OS&limit=20')['data'] if x['attributes']['state'] == 'READY_FOR_REVIEW']
sub = old[0] if old else api('POST', 'reviewSubmissions', {'data': {'type': 'reviewSubmissions', 'attributes': {'platform': 'MAC_OS'}, 'relationships': {'app': {'data': {'type': 'apps', 'id': APP}}}}})['data']
if not (old and api('GET', f"reviewSubmissions/{sub['id']}/items")['data']):
    api('POST', 'reviewSubmissionItems', {'data': {'type': 'reviewSubmissionItems', 'relationships': {
        'reviewSubmission': {'data': {'type': 'reviewSubmissions', 'id': sub['id']}}, 'appStoreVersion': {'data': {'type': 'appStoreVersions', 'id': v['id']}}}}})
r = api('PATCH', f"reviewSubmissions/{sub['id']}", {'data': {'type': 'reviewSubmissions', 'id': sub['id'], 'attributes': {'submitted': True}}})
note('submission: ' + r['data']['attributes']['state'])
