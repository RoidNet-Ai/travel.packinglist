import os,time,json,jwt,requests
key=os.environ['ASC_KEY_P8'].replace('\\n','\n')
tok=jwt.encode({'iss':os.environ['ASC_ISSUER_ID'],'iat':int(time.time()),'exp':int(time.time())+1200,'aud':'appstoreconnect-v1'},key,algorithm='ES256',headers={'kid':os.environ['ASC_KEY_ID'],'typ':'JWT'})
H={'Authorization':'Bearer '+tok}
B='https://api.appstoreconnect.apple.com'
APP='6847136313'
calls=[]
def get(p,**kw):
    r=requests.get(B+p,headers=H,params=kw)
    calls.append((p,r.status_code))
    try:
        return r.status_code,r.json()
    except Exception:
        return r.status_code,{}
def shot(base,ver_id):
    st,j=get(base+ver_id+'/appStoreReviewScreenshot')
    d=j.get('data') if isinstance(j,dict) else None
    if isinstance(d,dict):
        a=d.get('attributes') or {}
        return {'status':st,'id':d.get('id'),'fileName':a.get('fileName'),'fileSize':a.get('fileSize'),'uploaded':a.get('uploaded'),'state':a.get('assetDeliveryState')}
    return {'status':st,'none':True}
rows=[]
st,j=get('/v1/apps/'+APP+'/subscriptionGroups')
for g in (j.get('data') or []):
    st2,j2=get('/v1/subscriptionGroups/'+g['id']+'/subscriptions')
    for s in (j2.get('data') or []):
        st3,j3=get('/v1/subscriptions/'+s['id']+'/versions')
        for v in (j3.get('data') or []):
            rows.append({'kind':'subscription','productId':s['attributes'].get('productId'),'id':s['id'],'version':v['id'],'review':shot('/v1/subscriptions/',s['id'])})
st,j=get('/v1/apps/'+APP+'/inAppPurchasesV2',limit=50)
for iap in (j.get('data') or []):
    rec={'kind':'iap','productId':iap['attributes'].get('productId'),'id':iap['id'],'review':shot('/v2/inAppPurchases/',iap['id']),'tries':[]}
    for p in ['/v2/inAppPurchases/'+iap['id']+'/inAppPurchaseAvailability','/v1/inAppPurchases/'+iap['id']+'/inAppPurchaseAvailability']:
        stt,jj=get(p)
        d=jj.get('data') if isinstance(jj,dict) else None
        rec['tries'].append((p,stt))
        if stt==200 and isinstance(d,dict):
            rec['availability']={'id':d.get('id'),'attributes':d.get('attributes')}
            sta,ja=get('/v1/inAppPurchaseAvailabilities/'+d['id']+'/availableTerritories',limit=200)
            rec['territories']={'status':sta,'count':len((ja.get('data') or []) if isinstance(ja,dict) else [])}
            break
    rows.append(rec)
out={'generated':time.strftime('%Y-%m-%dT%H:%M:%SZ',time.gmtime()),'app':APP,'rows':rows,'calls':calls}
open('asc_state.json','w').write(json.dumps(out,ensure_ascii=False,indent=1))
lines=['# ASC state read (GET only)','','generated '+out['generated']+' · app '+APP,'','| kind | productId | id | screenshot file | size | uploaded | state | territories | newTerritories |','|---|---|---|---|---|---|---|---|---|']
for r in rows:
    rv=r.get('review') or {}
    ter=r.get('territories') or {}
    av=(r.get('availability') or {}).get('attributes') or {}
    lines.append('| %s | %s | %s | %s | %s | %s | %s | %s | %s |' % (r.get('kind'), r.get('productId'), r.get('id'), rv.get('fileName'), rv.get('fileSize'), rv.get('uploaded'), json.dumps(rv.get('state'),ensure_ascii=False), ter.get('count'), av.get('availableInNewTerritories')))
lines.append('')
lines.append('calls: '+', '.join([c[0].split('/v')[1]+'='+str(c[1]) for c in calls][:40]))
for _l in lines[5:]: print("::notice::"+_l)
print("::notice::CALLS "+", ".join([c[0].split("/v")[1]+"="+str(c[1]) for c in calls][:40]))
summ=os.environ.get('GITHUB_STEP_SUMMARY')
if summ:
    open(summ,'a').write('\n'.join(lines)+'\n')
print('\n'.join(lines))
