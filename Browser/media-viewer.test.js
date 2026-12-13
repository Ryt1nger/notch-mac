'use strict';
const test=require('node:test');
const assert=require('node:assert/strict');
const {typeFor,parseRange}=require('./media-viewer');
test('only supported media formats',()=>{
  assert.equal(typeFor('/tmp/PHOTO.JPG'),'image/jpeg');
  assert.equal(typeFor('/tmp/movie.mp4'),'video/mp4');
  assert.equal(typeFor('/tmp/song.mp3'),'audio/mpeg');
  for(const name of ['x.html','x.svg','x.js','x.pdf','x.app','x.exe','x.jpg.html'])assert.equal(typeFor(name),null);
});
test('byte ranges support media seeking and reject invalid requests',()=>{
  assert.deepEqual(parseRange(null,100),{start:0,end:99,partial:false});
  assert.deepEqual(parseRange('bytes=10-',100),{start:10,end:99,partial:true});
  assert.deepEqual(parseRange('bytes=-10',100),{start:90,end:99,partial:true});
  assert.deepEqual(parseRange('bytes=5-500',100),{start:5,end:99,partial:true});
  for(const value of ['bytes=100-','bytes=8-5','bytes=0-5,10-12','bytes=-0','bytes=-','items=1-2','bytes=99999999999999999999-'])assert.equal(parseRange(value,100),null);
});
