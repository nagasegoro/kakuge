"""画面(web/)に、試合中と同じ知らせを順に送り、表示が変わるかを確かめる"""
import http.server, json, os, subprocess, tempfile, threading, time
WEB = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'web')
TEST = '''<script>
const errors=[]; addEventListener('error',e=>errors.push(e.message+' '+e.lineno))
addEventListener('load',async()=>{const S=q=>document.querySelector(q),wait=t=>new Promise(r=>setTimeout(r,t)),p=d=>window.dispatchEvent(new MessageEvent('message',{data:d})),out={}
const inputs={cast:['down','forward','punch'],upper:['down','down','punch'],flurry:['down','forward','kick'],counter:['back','forward','punch'],tackle:['down','back','kick'],slam:['down','down','kick'],ground:['down','forward','throw']}
const card={rank:3,name:'G',points:1,text:'1-0',streak:null}
const shot={x:.4,y:.5,side:1,size:1,fly:true}
p({type:'look',name:'A',card}); out.look=!S('#look').hidden&&S('#look .card').textContent=='G1-0'; p({type:'look'}); out.lookOff=S('#look').hidden
p({type:'look',name:'N',level:2,uses:'u'}); out.uses=S('#look p').textContent=='u'; p({type:'look'}); p({type:'ask',text:'q',yes:'y',no:'n',seconds:5,card}); out.ask=!S('#ask').hidden; p({type:'ask'}); out.askOff=S('#ask').hidden
p({type:'open',inputs,names:['A','B'],cards:[card,card],effect:.6,me:1,wins:2,life:1000}); out.open=!S('#game').hidden
const hud=(l1,l2,w1,time,shots)=>p({type:'hud',far:5,shots,l1,l2,w1,w2:0,e1:1.5,e2:.25,g1:.3,g2:1,time})
hud(1000,1000,0,99,[]); hud(700,250,1,42,[]); 
out.life1=S('.left .life').style.width=='70%'; out.life2=S('.right .life').style.width=='25%'; out.low=S('.side.right').classList.contains('low'); out.shield=S('.left .shield b').style.width=='30%'&&S('.left .shield').classList.contains('thin')&&!S('.right .shield').classList.contains('thin'); out.meter=document.querySelectorAll('.left .meter .full').length==1&&S('.left .meter i:last-child b').style.width=='50%'&&S('.right .meter b').style.width=='25%'; out.clock=S('#clock').textContent=='42'; out.wins=document.querySelectorAll('.left .wins .on').length==1
hud(600,250,1,41,[shot]); await wait(200); hud(588,250,1,40,{}); out.lifeShot=S('.left .life').style.width=='58.8%'
for(const kind of ['hit','block','fall','swing','wave','upper','reversal','quake','crush','clash','crash','round','fight','ko','timeup','empty','finish']){p({type:'event',kind,strong:true,x:.5,y:.5,side:1,far:5,up:1,combo:3,counter:true,wave:kind=='hit',tech:kind=='block',target:2,winner:1,me:1,round:2}); await wait(60)}
out.tag=S('.tag.left').textContent!=''; out.combo=S('.combo.left b').textContent=='3'
p({type:'warn',x:.5}); out.warn=!S('#warn').hidden; p({type:'waiting',on:true}); p({type:'open',inputs,names:['A','B'],effect:.6,me:1,wins:2,life:1000,arts:0}); out.none=S('#guide .arts').textContent.includes('なし'); p({type:'open',inputs,names:['A','B'],effect:.6,me:1,wins:2,life:1000,arts:2}); out.one=S('#guide .arts').children.length==2; p({type:'open',inputs,names:['A','B'],effect:.6,me:1,wins:2,life:1000,arts:127}); p({type:'waiting',on:true}); out.arts=!S('#guide').textContent.includes('undefined')&&S('#guide .arts').children.length==8; out.wait=!S('#wait').hidden; p({type:'notice',text:'n'})
p({type:'open',inputs,names:['A','B'],effect:.6,me:0,wins:2,life:1000,arts:127}); p({type:'event',kind:'finish',winner:2,me:0}); out.watch=S('#guide').textContent=='Esc観戦をやめる'&&S('#call').textContent=='RIGHT WINS'; p({type:'open',inputs,names:['A','B'],effect:.6,me:1,wins:2,life:1000}); p({type:'open',lang:'en',inputs,names:['A','B'],effect:.6,me:1,wins:2,life:1000,arts:127}); drawMenu(); out.english=!/[ぁ-んァ-ヶ一-龠]/.test(S('#guide').textContent+S('#menu').textContent+S('#wait').textContent); p({type:'open',inputs,names:['A','B'],effect:.6,me:1,wins:2,life:1000}); hud(588,0,2,40,[]); p({type:'event',kind:'ko',winner:1,me:1}); await wait(1000); out.stay=!S('#game').classList.contains('done'); for(let k=0;k<40&&!out.fade;k++){await wait(200); out.fade=getComputedStyle(S('#top')).opacity=='0'} p({type:'close'}); out.close=S('#game').hidden
const count=[]; const add=fx.add; fx.add=(k,e)=>{count.push(k); add(k,e)}
p({type:'crowd',events:[{kind:'hit',strong:true,x:.5,y:.5,up:1,side:1,zoom:.4,loud:.3},{kind:'swing',loud:.2},{kind:'hit',loud:.2,side:1},{kind:'ko',loud:.2},{kind:'round'}],shots:[{x:.4,y:.5,side:-1,size:1,fly:true,zoom:.4}]}); await wait(120); out.crowd=count.join()=='strong'&&fx.busy()>0&&S('#game').hidden
p({type:'crowd',events:{},shots:{}}); for(let k=0;k<50&&fx.busy();k++) await wait(200); out.crowdEnd=!fx.busy()
const key=c=>window.dispatchEvent(new KeyboardEvent('keydown',{code:c,cancelable:true})), row=a=>S('#keys [data-a='+a+'] kbd').textContent, names={left:'l',right:'r',up:'u',down:'d',lp:'lp',hp:'hp',lk:'lk',hk:'hk',throw:'t'}
localStorage.removeItem('kakuge'); resetBinds()
p({type:'keys',inputs,known:9,words:{ja:true,title:'t',hint:'h',press:'p',reset:'r',done:'d',names}}); out.keysOpen=!S('#keys').hidden&&row('lp')=='U'&&S('#keys .arts').children.length==3&&S('#keys .arts').textContent.includes('当て身 後ろ→前→UかI')
S('#keys [data-a=lp]').click(); out.keysPick=row('lp')=='p'; key('KeyO'); out.keysSet=row('lp')=='O'&&JSON.parse(localStorage.getItem('kakuge')).lp=='KeyO'&&S('#keys .arts').textContent.includes('O')
S('#keys [data-a=hp]').click(); key('KeyO'); out.keysSwap=row('hp')=='O'&&row('lp')=='I'
S('#keys [data-a=up]').click(); key('Escape'); out.keysCancel=!S('#keys').hidden&&row('up')=='W'
S('#keys .reset').click(); out.keysReset=row('lp')=='U'&&row('hp')=='I'&&!localStorage.getItem('kakuge')
key('Escape'); out.keysClose=S('#keys').hidden
await wait(100); fetch('/r',{method:'POST',body:JSON.stringify({out,errors})})})
</script>'''
got = []
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(s):
        n = s.path.strip('/') or 'index.html'; f = os.path.join(WEB, os.path.basename(n)); ok = os.path.isfile(f)
        s.send_response(200 if ok else 404); s.send_header('Content-Type', {'html': 'text/html; charset=utf-8', 'js': 'text/javascript; charset=utf-8', 'css': 'text/css'}.get(n.split('.')[-1], 'text/plain')); s.end_headers()
        if ok:
            b = open(f, 'rb').read()
            s.wfile.write(b.replace(b'<body>', b'<body>' + TEST.encode(), 1) if n == 'index.html' else b)
    def do_POST(s): got.append(json.loads(s.rfile.read(int(s.headers['Content-Length'])))); s.send_response(200); s.end_headers()
    def log_message(s, *a): pass
srv = http.server.ThreadingHTTPServer(('127.0.0.1', 0), H); threading.Thread(target=srv.serve_forever, daemon=True).start()
p = subprocess.Popen([r'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe', '--headless=new', '--use-angle=swiftshader', '--enable-unsafe-swiftshader', '--no-first-run', '--window-size=1280,720', '--user-data-dir=' + tempfile.mkdtemp(), f'http://127.0.0.1:{srv.server_port}/'], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
t = time.time()
while not got and time.time() - t < 30: time.sleep(.2)
subprocess.run(['taskkill', '/PID', str(p.pid), '/T', '/F'], capture_output=True)
if not got: print('NG 結果が届かない')
else:
    bad = [k for k, v in got[0]['out'].items() if not v]
    print('OK 画面' if not bad and not got[0]['errors'] else 'NG 画面', len(got[0]['out']), '項目', bad, got[0]['errors'][:3])
