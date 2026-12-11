'use strict';
const MAX_FRAME = 65536;
function frame(message) {
  const data = Buffer.from(JSON.stringify(message), 'utf8');
  if (!data.length || data.length > MAX_FRAME) throw new Error('Frame size limit');
  const header = Buffer.alloc(4);header.writeUInt32BE(data.length);
  return Buffer.concat([header,data]);
}
class Decoder {
  constructor(accept) { this.buffer=Buffer.alloc(0);this.accept=accept; }
  feed(chunk) {
    if (chunk.length > MAX_FRAME*2) throw new Error('Input chunk limit');
    this.buffer=Buffer.concat([this.buffer,chunk]);
    while(this.buffer.length>=4) {
      const length=this.buffer.readUInt32BE();
      if (!length || length>MAX_FRAME) throw new Error('Frame size limit');
      if (this.buffer.length<length+4) break;
      const text=new TextDecoder('utf-8',{fatal:true}).decode(this.buffer.subarray(4,length+4));
      const value=JSON.parse(text);
      if (!value || Array.isArray(value) || typeof value!=='object') throw new Error('Object message required');
      this.buffer=this.buffer.subarray(length+4);this.accept(value);
    }
    if (this.buffer.length>MAX_FRAME+4) throw new Error('Input buffer limit');
  }
}
function pose(value) {
  if (!value || typeof value!=='object' || Array.isArray(value)) throw new Error('Invalid pose');
  const result={};
  for(const key of ['x','y','z','pitch','yaw','roll']) {
    const n=value[key];
    if(typeof n!=='number'||!Number.isFinite(n)||Math.abs(n)>(['x','y','z'].includes(key)?10000:360)) throw new Error('Invalid pose');
    result[key]=n;
  }
  return result;
}
function word(value) {
  if(typeof value!=='string'||value.length>160||!(value==='blank'||/^[a-z]+-[a-z]+-[a-z]+$/.test(value))) throw new Error('Invalid Magic Word');
  return value;
}
function text(value, max, pattern) {
  if(typeof value!=='string'||!value.length||value.length>max||/[\x00-\x1f\x7f]/.test(value)||(pattern&&!pattern.test(value))) throw new Error('Invalid text');
  return value;
}
module.exports={MAX_FRAME,frame,Decoder,pose,word,text};
