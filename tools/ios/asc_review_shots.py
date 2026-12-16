import os,time,hashlib
import jwt,requests
key=os.environ['ASC_KEY_P8'].replace('\\n','\n')
tok=jwt.encode({'iss':os.environ['ASC_ISSUER_ID'],'iat':int(time.time()),'exp':int(time.time())+1200,'aud':'appstoreconnect-v1'},key,algorithm='ES256',headers={'kid':os.environ['ASC_KEY_ID'],'typ':'JWT'})
H={'Authorization':f'Bearer {tok}','Content-Type':'application/json'}
B='https://api.appstoreconnect.apple.com'
APP='6847136313'; IMG='store/review/paywall.png'; data=open(IMG,'rb').read()
def get(p,**kw):
    r=requests.get(B+p,headers=H,params=kw); print('GET',p,r.status_code); return r.json().get('data',[])
def upload(kind,ver_id):
    base='/v1/subscriptions/' if kind.startswith('subscription') else '/v2/inAppPurchases/'
    r=requests.get(B+base+ver_id+'/appStoreReviewScreenshot',headers=H)
    print('EXISTING_SHOT',kind,r.status_code)
    if r.status_code==200 and r.json().get('data'):
        sid=r.json()['data']['id']
        d=requests.delete(f'{B}/v1/{kind}/{sid}',headers=H)
        print('DELETE_SHOT',sid,d.status_code)
    # kind: subscriptionVersionReviewScreenshots / inAppPurchaseVersionReviewScreenshots
    rel='subscription' if kind.startswith('subscription') else 'inAppPurchaseV2'
    body={'data':{'type':kind,'attributes':{'fileName':'paywall.png','fileSize':len(data)},
      'relationships':{rel:{'data':{'type':('subscriptions' if rel=='subscription' else 'inAppPurchases'),'id':ver_id}}}}}
    ver='v1'
    r=requests.post(f'{B}/{ver}/{kind}',headers=H,json=body); print('RESERVE',kind,ver_id,r.status_code,r.text[:300])
    if r.status_code>=400: return
    d=r.json()['data']; ops=d['attributes']['uploadOperations']
    for op in ops:
        chunk=data[op['offset']:op['offset']+op['length']]
        rr=requests.request(op['method'],op['url'],data=chunk,headers={h['name']:h['value'] for h in op.get('requestHeaders',[])})
        print('UPLOAD chunk',rr.status_code)
    md5=hashlib.md5(data).hexdigest()
    r=requests.patch(f"{B}/{ver}/{kind}/{d['id']}",headers=H,json={'data':{'type':kind,'id':d['id'],'attributes':{'uploaded':True,'sourceFileChecksum':md5}}})
    print('COMMIT',kind,r.status_code,r.text[:200])
# subscriptions
for g in get(f'/v1/apps/{APP}/subscriptionGroups'):
    for s in get(f"/v1/subscriptionGroups/{g['id']}/subscriptions"):
        for v in get(f"/v1/subscriptions/{s['id']}/versions"):
            print('SUB',s['attributes']['productId'],v['id'])
            upload('subscriptionAppStoreReviewScreenshots',s['id'])
# IAPs + availability
terr=[t['id'] for t in get('/v1/territories',limit=200)]
print('TERRITORIES',len(terr))
for iap in get(f'/v1/apps/{APP}/inAppPurchasesV2',limit=50):
    print('IAP',iap['attributes']['productId'],iap['id'])
    body={'data':{'type':'inAppPurchaseAvailabilities','attributes':{'availableInNewTerritories':True},
      'relationships':{'inAppPurchase':{'data':{'type':'inAppPurchases','id':iap['id']}},
      'availableTerritories':{'data':[{'type':'territories','id':t} for t in terr]}}}}
    r=requests.post(f'{B}/v1/inAppPurchaseAvailabilities',headers=H,json=body)
    print('IAP_AVAIL',r.status_code,r.text[:200])
    for v in get(f"/v2/inAppPurchases/{iap['id']}/versions"):
        upload('inAppPurchaseAppStoreReviewScreenshots',iap['id'])
print('RESULT review screenshots + IAP availability done')
