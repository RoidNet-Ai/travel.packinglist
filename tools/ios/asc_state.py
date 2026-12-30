import os,time,json,jwt,requests
key=os.environ['ASC_KEY_P8'].replace('\\n','\n')
tok=jwt.encode({'iss':os.environ['ASC_ISSUER_ID'],'iat':int(time.time()),'exp':int(time.time())+1200,'aud':'appstoreconnect-v1'},key,algorithm='ES256',headers={'kid':os.environ['ASC_KEY_ID'],'typ':'JWT'})
H={'Authorization':'Bearer '+tok}
B='https://api.appstoreconnect.apple.com'
APP='6847136313'
out={'generated':time.strftime('%Y-%m-%dT%H:%M:%SZ',time.gmtime()),'app':APP,'calls':[]}
def get(p,**kw):
    r=requests.get(B+p,headers=H,params=kw)
    out['calls'].append({'path':p,'status':r.status_code})
    try:
        return r.status_code,r.json()
    except Exception:
        return r.status_code,{}
def shot(base,ver_id):
    st,j=get(base+ver_id+'/appStoreReviewScreenshot')
    d=j.get('data') if isinstance(j,dict) else None
    return {'status':st,'id':(d.get('id') if isinstance(d,dict) else None),'attributes':(d.get('attributes') if isinstance(d,dict) else None)}
subs=[]
st,j=get('/v1/apps/'+APP+'/subscriptionGroups')
for g in (j.get('data') or []):
    st2,j2=get('/v1/subscriptionGroups/'+g['id']+'/subscriptions')
    for s in (j2.get('data') or []):
        st3,j3=get('/v1/subscriptions/'+s['id']+'/versions')
        for v in (j3.get('data') or []):
            subs.append({'subscription':s['id'],'productId':s['attributes'].get('productId'),'version':v['id'],'review':shot('/v1/subscriptions/',s['id'])})
out['subscriptions']=subs
iaps=[]
st,j=get('/v1/apps/'+APP+'/inAppPurchasesV2',limit=50)
for iap in (j.get('data') or []):
    rec={'id':iap['id'],'productId':iap['attributes'].get('productId'),'review':shot('/v2/inAppPurchases/',iap['id']),'tries':[]}
    for p in ['/v2/inAppPurchases/'+iap['id']+'/inAppPurchaseAvailability','/v1/inAppPurchases/'+iap['id']+'/inAppPurchaseAvailability']:
        stt,jj=get(p)
        d=jj.get('data') if isinstance(jj,dict) else None
        rec['tries'].append({'path':p,'status':stt})
        if stt==200 and isinstance(d,dict):
            rec['availability']={'id':d.get('id'),'attributes':d.get('attributes')}
            sta,ja=get('/v1/inAppPurchaseAvailabilities/'+d['id']+'/availableTerritories',limit=200)
            rec['territories']={'status':sta,'count':len((ja.get('data') or []) if isinstance(ja,dict) else [])}
            break
    iaps.append(rec)
out['iaps']=iaps
open('asc_state.json','w').write(json.dumps(out,ensure_ascii=False,indent=1))
print('SUBS',len(subs),'IAPS',len(iaps))
