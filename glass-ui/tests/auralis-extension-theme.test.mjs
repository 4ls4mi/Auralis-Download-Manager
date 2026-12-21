import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import vm from 'node:vm';

const context=vm.createContext({});
vm.runInContext(readFileSync(new URL('../../auralis-extension/appearance-profile.js',import.meta.url),'utf8'),context);
const model=context.__auralisAppearanceProfile;
const roles=['background','surface','text','muted','accent','border','positive','caution','destructive'];
const theme=(extra={})=>({id:'violet-rail',label:'Violet Rail',light:false,opaque:false,radius:8,
 colors:Object.fromEntries(roles.map(role=>[role,'#123456'])),...extra});

test('the extension keeps the panel outline and glass the app publishes',()=>{
 const read=model.readTheme(theme({outline:'faceted',glass:true}));
 assert.equal(read.outline,'faceted');
 assert.equal(read.glass,true);
});
test('records of older app versions still get their shapes',()=>{
 assert.equal(model.readTheme(theme({id:'fractured-pearl'})).outline,'fractured');
 assert.equal(model.readTheme(theme({id:'prismatic-glass'})).outline,'faceted');
 assert.equal(model.readTheme(theme()).outline,'round');
 assert.equal(model.readTheme(theme()).glass,false);
});
test('unknown outlines fall back to rounded panels',()=>{
 assert.equal(model.readTheme(theme({outline:'url(x)',glass:'yes'})).outline,'round');
 assert.equal(model.readTheme(theme({glass:'yes'})).glass,false);
});
