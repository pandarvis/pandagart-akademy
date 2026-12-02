import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { readFileSync, statSync } from 'node:fs';
import { createRequire } from 'node:module';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { pieces } from './partition.mjs';
import { db, measure, rate } from './mesure.mjs';

const dir = fileURLToPath(new URL('../../.godot/audio-composition/', import.meta.url));
const ffmpeg = process.env.FFMPEG || 'ffmpeg';
const hasFfmpeg = spawnSync(ffmpeg,['-version'],{windowsHide:true}).status === 0;
const meterUrl = 'data:text/javascript;base64,' +
  readFileSync(new URL('./mesure.mjs',import.meta.url)).toString('base64');
let browser, page;

function inspect(channels) {
  return { frames: channels[0].length, ...measure(channels) };
}
function readMaster(path) {
  const b = readFileSync(path);
  assert.equal(b.toString('ascii',8,16),'WAVEfmt ');
  assert.equal(b.readUInt16LE(20),1);
  assert.equal(b.readUInt16LE(22),2);
  assert.equal(b.readUInt16LE(34),16);
  assert.equal(b.readUInt32LE(24),rate);
  const n = b.readUInt32LE(40)/4;
  const smpl = 44+4*n;
  assert.equal(b.toString('ascii',smpl,smpl+4),'smpl');
  assert.equal(b.readUInt32LE(smpl+36),1);
  assert.equal(b.readUInt32LE(smpl+52),0);
  assert.equal(b.readUInt32LE(smpl+56),n-1);
  return inspect([0,1].map(ch =>
    Float32Array.from({ length:n }, (_, i) => b.readInt16LE(44+4*i+2*ch)/32768)));
}
async function readOgg(path) {
  const b = readFileSync(path);
  assert.equal(b.toString('ascii',29,35),'vorbis');
  assert.equal(b[39],2);
  assert.equal(b.readUInt32LE(40),rate);
  if (hasFfmpeg) {
    const res = spawnSync(ffmpeg,['-v','error','-i',path,'-f','f32le','pipe:1'],
      {windowsHide:true,maxBuffer:160*1024*1024});
    assert.equal(res.status,0,res.stderr?.toString());
    const data = res.stdout;
    return inspect([0,1].map(ch => Float32Array.from({length:data.length/8},
      (_,i) => data.readFloatLE(i*8+4*ch))));
  }
  if (!browser) {
    const require = createRequire(import.meta.url);
    const { chromium } = require(process.env.PLAYWRIGHT_PATH || 'playwright');
    browser = await chromium.launch({executablePath:process.env.CHROME_BIN || undefined});
    page = await browser.newPage();
  }
  return await page.evaluate(async ({ file, meter }) => {
    const { measure, rate } = await import(meter);
    const context = new OfflineAudioContext(2,1,rate);
    const buffer = await context.decodeAudioData(Uint8Array.from(atob(file),c=>c.charCodeAt(0)).buffer);
    if (buffer.numberOfChannels !== 2) throw Error('Expected stereo');
    return { frames:buffer.length, ...measure([buffer.getChannelData(0),buffer.getChannelData(1)]) };
  }, {file:b.toString('base64'),meter:meterUrl});
}

let total = 0;
try {
  for (const [id,score] of Object.entries(pieces)) {
    const wav = join(dir,id+'.wav'), ogg = join(dir,id+'.ogg');
    const n = Math.round(score.bars.length*score.beats*60/score.bpm*rate);
    const master = readMaster(wav);
    const delivery = await readOgg(ogg);
    for (const [label,m] of [['WAV',master],['OGG',delivery]]) {
      console.log([id,label,m.frames,(m.frames/rate).toFixed(3),
        m.lufs.toFixed(2),db(m.peak).toFixed(2),m.seam ? db(m.seam).toFixed(2) : '−∞',
        'local '+db(m.localSlope).toFixed(2),statSync(label==='WAV' ? wav : ogg).size].join('\t'));
      assert.equal(m.frames,n,id+' '+label+' frame count');
      assert.ok(Math.abs(m.lufs+20.5)<.5,id+' '+label+' integrated loudness');
      assert.ok(m.peak<.8,id+' '+label+' peak');
      assert.ok(m.seam<.001 && m.seam<=1.3*m.localSlope,id+' '+label+' loop boundary');
    }
    total += statSync(ogg).size;
  }
  assert.ok(total<15000000,'iPhone budget');
  console.log('OGG total:',total,'bytes');
} finally {
  await browser?.close();
}
