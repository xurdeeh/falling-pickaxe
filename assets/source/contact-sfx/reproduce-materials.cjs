// Build only from original, already-shipped material hit PCM. No downloads.
const fs=require('fs'), path=require('path');
const root=path.resolve(__dirname,'../../..');
for (const group of ['dirt','gravel','ore','amethyst']) {
 const input=fs.readFileSync(path.join(root,'assets/sfx',group+'_hit_1.wav'));
 const start=input.indexOf('data')+8,rate=input.readUInt32LE(24);
 if(input.toString('ascii',0,4)!=='RIFF'||input.readUInt16LE(20)!==1||input.readUInt16LE(22)!==1||input.readUInt16LE(34)!==16||rate!==44100||start<8)throw Error('Unsupported source WAV: '+group);
 const src=[];for(let i=start;i<input.length;i+=2)src.push(input.readInt16LE(i)/32768);
 const srcPeak=Math.max(...src.map(Math.abs)), lead=Math.round(rate*.001);
 const first=Math.max(0,src.findIndex(v=>Math.abs(v)>=srcPeak*.09)-lead), count=Math.round(rate*.038);
 // Rounded attack/tail to prevent clicks; lower the pitch detail very slightly
 // with a one-pole low pass. Quieter than normal material damage, no new layer.
 const lp=1-Math.exp(-2*Math.PI*3200/rate);let z=0;
 const tap=Array.from({length:count},(_,i)=>{z+=lp*((src[first+i]||0)-z);
  return z*Math.min(1,i/(.001*rate))*(.5-.5*Math.cos(Math.PI*Math.min(1,(count-1-i)/(.012*rate))));});
 const scale=Math.min(1,Math.pow(10,-17.5/20)/Math.max(...tap.map(Math.abs)));
 const out=Buffer.alloc(44+count*2);
 out.write('RIFF',0);out.writeUInt32LE(out.length-8,4);out.write('WAVEfmt ',8);out.writeUInt32LE(16,16);
 out.writeUInt16LE(1,20);out.writeUInt16LE(1,22);out.writeUInt32LE(rate,24);out.writeUInt32LE(rate*2,28);out.writeUInt16LE(2,32);out.writeUInt16LE(16,34);out.write('data',36);out.writeUInt32LE(count*2,40);
 for(let i=0;i<count;i++)out.writeInt16LE(Math.round(tap[i]*scale*32767),44+i*2);
 const dest=path.join(root,'assets/contact_sfx',group+'.wav');
 if(process.argv.includes('--verify')){if(!fs.readFileSync(dest).equals(out))throw Error('Mismatch: '+group);}else fs.writeFileSync(dest,out);
}
