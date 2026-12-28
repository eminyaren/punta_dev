from pathlib import Path
import ast,re,subprocess,tempfile,os
src=Path('PuntaWeb/main.m').read_text()
s=src.split('static const char *kMediaDiagnostics =',1)[1].split('WebKitUserScript *diagScript',1)[0]
js=''.join(ast.literal_eval(x.strip().rstrip(';')) for x in s.splitlines() if x.strip())
pre="""const location={hostname:"www.youtube.com"}, events={}, document={addEventListener:(k,f)=>events[k]=f,querySelector:()=>v};
class HTMLMediaElement {}
const v=Object.assign(new HTMLMediaElement(),{currentTime:43,readyState:4,networkState:1,buffered:{length:1,start:()=>40,end:()=>53},paused:true,videoWidth:1920,videoHeight:1080});
let tick=null; function setInterval(f,ms){if(ms!==1000)throw Error();return tick=f} function clearInterval(){tick=null}"""
post="""events.pause({type:'pause',target:v});document.fullscreenElement=v;events.fullscreenchange({type:'fullscreenchange',target:document});
for(let i=0;i<25 && tick;i++)tick();"""
out=subprocess.check_output(['node','-e',pre+js+post],text=True)
print(*out.splitlines()[:2],sep='\n')
print('fs_tick count',out.count('fs_tick'))
assert out.count('fs_tick')==20
delay=round(float(re.search(r'@selector\(completePendingFullscreenAck\).*afterDelay: ([\d.]+)',src)[1])*1000)
print("Model: one shared pending flag, no second resize")
pending=None
for t,event in sorted([(0,'enter'),(20,'resize'),(130,'exit'),(delay,'timer1'),(130+delay,'timer2')]):
    if event in ('enter','exit'): pending=(t,event)
    elif pending:
        print(event,t,'ack',pending[1], 'delay',t-pending[0],'ms')
        pending=None
with tempfile.TemporaryDirectory() as base:
    for name in ('first','second'):
        p=Path(base,name); p.mkdir(); (p/'note.txt').write_text(name)
    print('relative payload note.txt: caller',Path(base,'second','note.txt').read_text(),'receiver',Path(base,'first','note.txt').read_text())
