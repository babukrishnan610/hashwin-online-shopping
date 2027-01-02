const CACHE_NAME="ikh-market-v41";
const APP_SHELL=["./","./index.html","./my-orders.html","./my-profile.html","./my-order.html","./manifest.webmanifest","./ikh-icon.svg"];
self.addEventListener("install",event=>event.waitUntil(caches.open(CACHE_NAME).then(cache=>cache.addAll(APP_SHELL))));
self.addEventListener("activate",event=>event.waitUntil(caches.keys().then(keys=>Promise.all(keys.filter(key=>key!==CACHE_NAME).map(key=>caches.delete(key))))));
self.addEventListener("fetch",event=>{if(event.request.method!=="GET"||new URL(event.request.url).origin!==self.location.origin)return;event.respondWith(fetch(event.request).then(response=>{const copy=response.clone();caches.open(CACHE_NAME).then(cache=>cache.put(event.request,copy));return response}).catch(()=>caches.match(event.request).then(response=>response||caches.match("./index.html"))))});
self.addEventListener("push",event=>{
 let data={};try{data=event.data?event.data.json():{}}catch(e){data={body:event.data?.text()||""}}
 const count=Math.max(0,Number(data.count||1));
 event.waitUntil((async()=>{
  try{if(count&&self.registration.setAppBadge)await self.registration.setAppBadge(count);else if(!count&&self.registration.clearAppBadge)await self.registration.clearAppBadge()}catch(e){}
  await self.registration.showNotification(data.title||"IKH Market · New Order",{
   body:data.body||("New order received. Total "+count+" Pending pending orders."),
   icon:"./ikh-icon.svg",badge:"./ikh-icon.svg",tag:"ikh-pending-orders",renotify:true,
   data:{url:data.url||"./admin.html"}
  });
 })());
});
self.addEventListener("notificationclick",event=>{
 event.notification.close();
 const target=new URL(event.notification.data?.url||"./admin.html",self.location.origin).href;
 event.waitUntil(clients.matchAll({type:"window",includeUncontrolled:true}).then(list=>{
  for(const client of list){if(client.url.startsWith(self.location.origin)){client.focus();return client.navigate(target)}}
  return clients.openWindow(target);
 }));
});
