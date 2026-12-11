import 'dart:convert';

/// The page the phone opens (see `PhoneRepoServer`): the TV's repositories,
/// a field to add more (one per line), a remove button on each, and Save,
/// which proposes the new list and waits for the TV's answer. Self-contained:
/// no script or style from elsewhere, so it works on a network without the
/// internet. The token stays in the page's own address and goes back with
/// every request.
String phoneRepoPage({required String title, required String inputHint}) {
  final safeTitle = htmlEscape.convert(title);
  final safeHint = htmlEscape.convert(inputHint);
  return '''<!doctype html>
<html lang="en"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>SkyStream · $safeTitle</title>
<style>
:root{color-scheme:dark;--bg:#0f1115;--card:#1a1d24;--fg:#e8eaf0;--mut:#9aa1ad;--acc:#7aa2ff;--err:#ff7a7a;--ok:#6fdc8c}
*{box-sizing:border-box}body{margin:0;font:16px/1.45 system-ui,-apple-system,Segoe UI,Roboto,sans-serif;background:var(--bg);color:var(--fg)}
main{max-width:640px;margin:0 auto;padding:20px 16px 48px}h1{font-size:20px;margin:0 0 4px}p{color:var(--mut);margin:0 0 16px}
.card{background:var(--card);border-radius:14px;padding:14px;margin:0 0 14px}
ul{list-style:none;margin:0;padding:0}li{display:flex;gap:10px;align-items:center;padding:10px 0;border-bottom:1px solid #262a33}
li:last-child{border-bottom:0}li .t{flex:1;min-width:0}li .n{font-weight:600}li .u{color:var(--mut);font-size:13px;word-break:break-all}
li.gone .t{opacity:.45;text-decoration:line-through}li.new .n::after{content:" · new";color:var(--acc);font-weight:400}
button{font:inherit;border:0;border-radius:10px;padding:10px 14px;background:#2a2f3a;color:var(--fg)}
button.p{background:var(--acc);color:#0b1020;font-weight:600;width:100%;padding:13px}button:disabled{opacity:.5}
textarea{width:100%;min-height:84px;font:inherit;color:var(--fg);background:#11141a;border:1px solid #2c313c;border-radius:10px;padding:10px}
.row{display:flex;gap:8px;margin-top:8px}.row button{flex:1}#msg{min-height:24px;margin:10px 0 0;color:var(--mut)}
#msg.err{color:var(--err)}#msg.ok{color:var(--ok)}.empty{color:var(--mut);padding:8px 0}
</style></head><body><main>
<h1>$safeTitle repositories</h1>
<p>Changes are applied after you confirm them on the TV.</p>
<div class="card"><ul id="list"><li class="empty">Loading…</li></ul></div>
<div class="card"><textarea id="add" placeholder="$safeHint"></textarea>
<div class="row"><button id="addBtn" type="button">Add to list</button></div></div>
<button class="p" id="save" type="button">Save and send to TV</button>
<div id="msg"></div>
</main><script>
(function(){
  var token=new URLSearchParams(location.search).get('t')||'';
  var q='?t='+encodeURIComponent(token);
  var original=[],items=[];
  var list=document.getElementById('list'),msg=document.getElementById('msg'),save=document.getElementById('save');
  function say(text,kind){msg.textContent=text;msg.className=kind||'';}
  function render(){
    list.innerHTML='';
    if(!items.length){var e=document.createElement('li');e.className='empty';e.textContent='No repositories yet.';list.appendChild(e);return;}
    items.forEach(function(it,i){
      var li=document.createElement('li');if(it.gone)li.className='gone';else if(it.fresh)li.className='new';
      var t=document.createElement('div');t.className='t';
      var n=document.createElement('div');n.className='n';n.textContent=it.name||it.url;
      var u=document.createElement('div');u.className='u';u.textContent=it.url;
      t.appendChild(n);t.appendChild(u);li.appendChild(t);
      var b=document.createElement('button');b.type='button';b.textContent=it.gone?'Undo':'Remove';
      b.onclick=function(){if(it.fresh){items.splice(i,1);}else{it.gone=!it.gone;}render();};
      li.appendChild(b);list.appendChild(li);
    });
  }
  function load(){
    fetch('/api/repositories'+q).then(function(r){if(!r.ok)throw new Error('HTTP '+r.status);return r.json();})
    .then(function(data){original=data;items=data.map(function(d){return{url:d.url,name:d.name};});render();})
    .catch(function(e){say('Could not reach the TV: '+e.message+'. Keep the QR screen open on the TV.','err');});
  }
  document.getElementById('addBtn').onclick=function(){
    var box=document.getElementById('add');
    box.value.split(/[\\r\\n]+/).map(function(s){return s.trim();}).filter(Boolean).forEach(function(url){
      if(!items.some(function(it){return it.url===url;}))items.push({url:url,name:'',fresh:true});
    });
    box.value='';render();
  };
  function poll(id,tries){
    fetch('/api/status/'+encodeURIComponent(id)+q).then(function(r){return r.json();}).then(function(d){
      if(d.status==='confirmed'){say('Applied on the TV.','ok');save.disabled=false;load();}
      else if(d.status==='rejected'){say('Rejected on the TV.','err');save.disabled=false;load();}
      else if(tries>0){setTimeout(function(){poll(id,tries-1);},1000);}
      else{say('No answer from the TV.','err');save.disabled=false;}
    }).catch(function(){say('Lost the TV.','err');save.disabled=false;});
  }
  save.onclick=function(){
    var pending=document.getElementById('add').value.trim();
    if(pending){document.getElementById('addBtn').onclick();}
    var urls=items.filter(function(it){return !it.gone;}).map(function(it){return it.url;});
    save.disabled=true;say('Waiting for the TV to confirm…');
    fetch('/api/repositories'+q,{method:'POST',headers:{'Content-Type':'application/json'},body:JSON.stringify({urls:urls})})
    .then(function(r){return r.json().then(function(d){if(!r.ok)throw new Error(d.error||('HTTP '+r.status));return d;});})
    .then(function(d){if(d.status==='confirmed'){say('Nothing changed.','ok');save.disabled=false;load();}else{poll(d.id,180);}})
    .catch(function(e){say(e.message,'err');save.disabled=false;});
  };
  load();
})();
</script></body></html>
''';
}
