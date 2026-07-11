
const CACHE='civil2k29-v9.3.15';
const CORE=['./','./index.html','./manifest.webmanifest','./push-config.js'];
self.addEventListener('install',e=>e.waitUntil(caches.open(CACHE).then(c=>c.addAll(CORE)).then(()=>self.skipWaiting())));
self.addEventListener('activate',e=>e.waitUntil(caches.keys().then(keys=>Promise.all(keys.filter(k=>k!==CACHE).map(k=>caches.delete(k)))).then(()=>self.clients.claim())));
self.addEventListener('fetch',e=>{if(e.request.method==='GET')e.respondWith(fetch(e.request).catch(()=>caches.match(e.request)));});
self.addEventListener('push',event=>{
  let data={title:'Civil 2K29 Hub',body:'New class update',url:'./'};
  try{data={...data,...event.data.json()}}catch(_){}
  event.waitUntil(self.registration.showNotification(data.title,{body:data.body,icon:'./icon-192.svg',badge:'./icon-192.svg',tag:data.tag||'civil2k29-v9.3.15',renotify:true,data:{url:data.url||'./'}}));
});
self.addEventListener('notificationclick',event=>{
  event.notification.close();
  event.waitUntil(clients.matchAll({type:'window',includeUncontrolled:true}).then(list=>{
    for(const c of list){if('focus' in c){c.navigate(event.notification.data.url);return c.focus();}}
    return clients.openWindow(event.notification.data.url);
  }));
});
