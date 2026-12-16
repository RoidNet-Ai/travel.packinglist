import os,sys,time,base64,json
import jwt,requests
key=os.environ['ASC_KEY_P8'].replace('\\n','\n')
tok=jwt.encode({'iss':os.environ['ASC_ISSUER_ID'],'iat':int(time.time()),'exp':int(time.time())+900,'aud':'appstoreconnect-v1'},key,algorithm='ES256',headers={'kid':os.environ['ASC_KEY_ID'],'typ':'JWT'})
H={'Authorization':f'Bearer {tok}'}
r=requests.get('https://api.appstoreconnect.apple.com/v1/certificates',headers=H,params={'limit':200})
print('LIST',r.status_code)
certs=r.json().get('data',[])
for c in certs:
    a=c['attributes']; print(c['id'],a.get('certificateType'),a.get('name'),a.get('expirationDate'))
if len(sys.argv)>1 and sys.argv[1]=='revoke-dev':
    dev=[c for c in certs if 'DEVELOPMENT' in (c['attributes'].get('certificateType') or '') and 'Created via API' in (c['attributes'].get('name') or '')]
    dev.sort(key=lambda c:c['attributes'].get('expirationDate') or '')
    # Keep the two longest-lived development certs; revoke the rest so
    # automatic signing can create one for this bundle.
    for c in dev[:-2]:
        d=requests.delete(f"https://api.appstoreconnect.apple.com/v1/certificates/{c['id']}",headers=H)
        print('REVOKE',c['id'],c['attributes'].get('certificateType'),d.status_code)
