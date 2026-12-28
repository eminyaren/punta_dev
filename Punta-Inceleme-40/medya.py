from pathlib import Path
import ast,subprocess
s=Path("PuntaWeb/main.m").read_text().split('static const char *kMediaDiagnostics =',1)[1].split('WebKitUserScript *diagScript',1)[0]
js=''.join(ast.literal_eval(x.strip().rstrip(';')) for x in s.splitlines() if x.strip())
pre="""const location={hostname:"www.youtube.com"}, events={}, document={addEventListener:(k,f)=>events[k]=f};
class HTMLMediaElement {}
const v=Object.assign(new HTMLMediaElement(),{currentTime:43,readyState:4,networkState:1,buffered:{length:0},paused:false});"""
post="""for(const type of ['playing','fullscreenchange','pause','waiting','stalled','playing']){
v.paused=type==='pause';
console.log(type, events[type]?'registered':'absent');
if(events[type])events[type]({type,target:v});
}"""
subprocess.run(['node','-e',pre+js+post],check=True)
