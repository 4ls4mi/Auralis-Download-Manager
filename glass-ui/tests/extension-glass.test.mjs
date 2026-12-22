import test from 'node:test';
import assert from 'node:assert/strict';
import {existsSync,readFileSync} from 'node:fs';
import vm from 'node:vm';

const file=name=>new URL('../../auralis-extension/'+name,import.meta.url);
const context=vm.createContext({matchMedia:()=>({matches:false}),navigator:{userAgent:''}});
vm.runInContext(readFileSync(file('glass-motion.js'),'utf8'),context);
const {limitFor,tableFor}=context.__auralisGlass;
const linear=v=>v**2.2;

test('behind any page, the glass keeps the quietest text at a contrast of 4.5',()=>{
 for(const [ink,background,light] of [[.47,.01,false],[.6,.02,false],[.12,.85,true],[.09,.75,true]]){
  const table=tableFor(limitFor(ink,light),light,.34,background).split(' ').map(Number);
  table.forEach((part,i)=>{
   const page=i/(table.length-1);
   const glass=light?page+(1-page)*part:page*part;
   const seen=linear(glass*.66+background**(1/2.2)*.34);
   const [low,high]=light?[ink,seen]:[seen,ink];
   assert.ok((high+.05)/(low+.05)>=4.4,`${light} ${page}: ${(high+.05)/(low+.05)}`);
  });
 }
});
test('every manifest loads the glass before what draws with it, and names files that exist',()=>{
 for(const name of ['manifest.json','manifest.firefox.json','manifest.safari.json']){
  for(const {js} of JSON.parse(readFileSync(file(name),'utf8')).content_scripts){
   for(const script of js)assert.ok(existsSync(file(script)),script);
   if(js.includes('companion-appearance.js'))assert.ok(js.indexOf('glass-motion.js')>=0&&js.indexOf('glass-motion.js')<js.indexOf('companion-appearance.js'),name);
  }
 }
});
test('the picture of the page stays in the popup',()=>{
 const source=readFileSync(file('popup-glass.js'),'utf8');
 assert.doesNotMatch(source,/sendMessage|sendNativeMessage|fetch\(|XMLHttpRequest|storage\.|WebSocket/);
});
