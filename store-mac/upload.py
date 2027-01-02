# מכין את דף ה-Mac: מעתיק טקסטים חסרים מדף האייפון, קובע שחרור ידני ומעלה תמונות. לא מוחק, לא מגיש.
import os, sys, time, glob, hashlib, jwt, requests
APP, KIND = '6855440450', 'APP_DESKTOP'
B = 'https://api.appstoreconnect.apple.com/v1/'
def note(m, k='notice'): print(f'::{k}::{m}')
def api(m, path, body=None):
    t = jwt.encode({'iss': os.environ['ISSUER'], 'iat': int(time.time()), 'exp': int(time.time()) + 600, 'aud': 'appstoreconnect-v1'},
                   os.environ['KEY_P8'], algorithm='ES256', headers={'kid': os.environ['KEY_ID']})
    r = requests.request(m, B + path, json=body, headers={'Authorization': 'Bearer ' + t}, timeout=60)
    if r.status_code >= 300:
        e = r.json().get('errors', [{}])[0] if r.text else {}
        note(f"{m} {path.split('?')[0]} {r.status_code} {e.get('code')} {e.get('detail')}", 'error'); sys.exit(1)
    return r.json()
vs = api('GET', f'apps/{APP}/appStoreVersions?filter[platform]=MAC_OS&limit=10')['data']
vs = [v for v in vs if v['attributes'].get('appStoreState') == 'PREPARE_FOR_SUBMISSION']
if len(vs) != 1: note(f'expected one Mac version in preparation, found {len(vs)}', 'error'); sys.exit(1)
locs = api('GET', f"appStoreVersions/{vs[0]['id']}/appStoreVersionLocalizations")['data']
if vs[0]['attributes'].get('releaseType') != 'MANUAL':
    api('PATCH', f"appStoreVersions/{vs[0]['id']}", {'data': {'type': 'appStoreVersions', 'id': vs[0]['id'], 'attributes': {'releaseType': 'MANUAL'}}})
ios = [v for v in api('GET', f'apps/{APP}/appStoreVersions?filter[platform]=IOS&limit=10')['data'] if v['attributes']['versionString'] == '1.0'][0]
src = [l['attributes'] for l in api('GET', f"appStoreVersions/{ios['id']}/appStoreVersionLocalizations")['data'] if l['attributes']['locale'] == 'he'][0]
if not vs[0]['attributes'].get('copyright') and ios['attributes'].get('copyright'):
    api('PATCH', f"appStoreVersions/{vs[0]['id']}", {'data': {'type': 'appStoreVersions', 'id': vs[0]['id'], 'attributes': {'copyright': ios['attributes']['copyright']}}})
note('languages: ' + ', '.join(l['attributes']['locale'] for l in locs))
loc = [l for l in locs if l['attributes']['locale'] == 'he']
if not loc: note('no Hebrew page', 'error'); sys.exit(1)
new = {k: src[k] for k in ('description', 'keywords', 'supportUrl', 'marketingUrl', 'promotionalText') if src.get(k) and not loc[0]['attributes'].get(k)}
if new: api('PATCH', 'appStoreVersionLocalizations/' + loc[0]['id'], {'data': {'type': 'appStoreVersionLocalizations', 'id': loc[0]['id'], 'attributes': new}})
note('copied from the iPhone page: ' + (', '.join(new) or 'nothing needed'))
sets = api('GET', f"appStoreVersionLocalizations/{loc[0]['id']}/appScreenshotSets")['data']
cur = [s for s in sets if s['attributes']['screenshotDisplayType'] == KIND]
if cur:
    sid = cur[0]['id']
    have = api('GET', f'appScreenshotSets/{sid}/appScreenshots')['data']
    if have: note('already has pictures, nothing changed: ' + ', '.join(h['attributes']['fileName'] for h in have), 'error'); sys.exit(1)
else:
    sid = api('POST', 'appScreenshotSets', {'data': {'type': 'appScreenshotSets', 'attributes': {'screenshotDisplayType': KIND},
        'relationships': {'appStoreVersionLocalization': {'data': {'type': 'appStoreVersionLocalizations', 'id': loc[0]['id']}}}}})['data']['id']
ids = []
for f in sorted(glob.glob(os.path.join(os.path.dirname(os.path.abspath(__file__)), '*.png'))):
    d = open(f, 'rb').read()
    s = api('POST', 'appScreenshots', {'data': {'type': 'appScreenshots', 'attributes': {'fileName': os.path.basename(f), 'fileSize': len(d)},
        'relationships': {'appScreenshotSet': {'data': {'type': 'appScreenshotSets', 'id': sid}}}}})['data']
    for o in s['attributes']['uploadOperations']:
        r = requests.request(o['method'], o['url'], data=d[o['offset']:o['offset'] + o['length']], headers={h['name']: h['value'] for h in o['requestHeaders']}, timeout=120)
        if r.status_code >= 300: note(f'upload failed {r.status_code}', 'error'); sys.exit(1)
    api('PATCH', 'appScreenshots/' + s['id'], {'data': {'type': 'appScreenshots', 'id': s['id'], 'attributes': {'uploaded': True, 'sourceFileChecksum': hashlib.md5(d).hexdigest()}}})
    ids.append(s['id'])
bad = True
for _ in range(20):
    time.sleep(6)
    st = [(a['fileName'], a['assetDeliveryState']['state'], str(a['assetDeliveryState'].get('errors') or '')) for a in (api('GET', 'appScreenshots/' + i)['data']['attributes'] for i in ids)]
    if all(x[1] in ('COMPLETE', 'FAILED') for x in st): bad = any(x[1] == 'FAILED' for x in st); break
note('pictures: ' + '; '.join(' '.join(x) for x in st)); sys.exit(1 if bad else 0)
