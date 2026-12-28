# Her zamanlayıcı çağrısında hazır kare bulunduğu varsayımı
from pathlib import Path
import re
s=Path("PuntaWeb/main.m").read_text()
tick=float(re.search(r'glibPumpTimer = .*?scheduledTimerWithTimeInterval: ([0-9.]+)',s)[1])
limit=1/float(re.search(r'NSTimeInterval minFrame = 1.0 / ([0-9.]+);',s)[1])
last=0
for i in range(1,9):
    now=i*tick
    ready=now-last>=limit
    print(round(now*1000),"ms", "complete" if ready else "pending")
    if ready: last=now
