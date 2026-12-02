// Optional Vorbis delivery step. Use ffmpeg when available; the local VLC 3
// fallback closes each stream at exactly the number of frames in its master.
import { spawnSync } from 'node:child_process';
import { existsSync, mkdtempSync, readFileSync, rmSync, writeFileSync, renameSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { pieces } from './partition.mjs';

const dir = fileURLToPath(new URL('../../.godot/audio-composition/', import.meta.url));
const ffmpeg = process.env.FFMPEG || 'ffmpeg';
const hasFfmpeg = spawnSync(ffmpeg, ['-version'], { windowsHide: true }).status === 0;
const vlc = process.env.VLC || (process.platform === 'win32' ?
  join(process.env.ProgramFiles, 'VideoLAN', 'VLC', 'vlc.exe') : 'vlc');

function run(bin, args, cwd) {
  const res = spawnSync(bin, args, { cwd, windowsHide: true, encoding: 'utf8' });
  if (res.error || res.status !== 0) throw res.error || Error(res.stderr.slice(-2000));
}

// VLC's muxer uses microsecond timestamps and writes a separate empty EOS
// packet. For its two-mode libvorbis output, reconstruct the audio clock
// from the overlapping transform sizes. Keep the final partial window.
function finishVlcStream(data, frames) {
  const packets = [];
  let parts = [];
  for (let at=0; at<data.length;) {
    if (data.toString('ascii',at,at+4) !== 'OggS') throw Error('Invalid Ogg page');
    const n = data[at+26];
    let payload = at+27+n;
    for (let j=0; j<n; j++) {
      const count = data[at+27+j];
      parts.push(data.subarray(payload,payload+count));
      payload += count;
      if (count < 255) {
        packets.push(Buffer.concat(parts));
        parts = [];
      }
    }
    at = payload;
  }
  if (packets[0]?.toString('ascii',1,7) !== 'vorbis') throw Error('Expected Vorbis');
  const sizes = [1 << (packets[0][28]&15), 1 << (packets[0][28]>>4)];
  const pages = [];
  function page(group, position, flags) {
    const lengths = [];
    for (const packet of group) {
      let n = packet.length;
      while (n >= 255) { lengths.push(255); n -= 255; }
      lengths.push(n);
    }
    if (lengths.length > 255) throw Error('Too many segments in Ogg page');
    const head = Buffer.alloc(27+lengths.length);
    head.write('OggS'); head[5] = flags;
    head.writeBigInt64LE(BigInt(position),6);
    head.writeUInt32LE(data.readUInt32LE(14),14);
    head.writeUInt32LE(pages.length,18);
    head[26] = lengths.length;
    head.set(lengths,27);
    const raw = Buffer.concat([head,...group]);
    let crc = 0;
    for (const byte of raw) {
      crc ^= byte << 24;
      for (let i=0; i<8; i++) crc = (crc << 1) ^ (crc < 0 ? 0x04c11db7 : 0);
    }
    raw.writeUInt32LE(crc >>> 0,22);
    pages.push(raw);
  }
  page([packets[0]],0,2);
  page(packets.slice(1,3),0,0);
  let group = [], previous = 0, time = 0;
  for (const packet of packets.slice(3)) {
    if (!packet.length) continue;
    if (packet[0]&1) throw Error('Unexpected non-audio Vorbis packet');
    const size = sizes[(packet[0]>>1)&1];
    if (previous) time += (previous+size)/4;
    previous = size;
    group.push(packet);
    if (time >= frames) {
      page(group,frames,4);
      return Buffer.concat(pages);
    }
    if (group.length >= 16) { page(group,time,0); group = []; }
  }
  throw Error('Incomplete Vorbis tail');
}

function encode(id, scratch) {
  const wav = join(dir,id+'.wav');
  const temp = join(dir,id+'.ogg.tmp');
  if (hasFfmpeg) {
    run(ffmpeg,['-hide_banner','-loglevel','error','-y','-i',wav,'-c:a','libvorbis','-q:a','3.5','-f','ogg',temp],scratch);
  } else {
    const source = readFileSync(wav);
    const bytes = source.readUInt32LE(40);
    // Let the codec inspect the start of the next cycle for its lookahead.
    const extension = source.subarray(44,44+44100*4);
    const padded = Buffer.concat([source.subarray(0,44+bytes),extension]);
    padded.writeUInt32LE(bytes+extension.length,40);
    padded.writeUInt32LE(padded.length-8,4);
    writeFileSync(join(scratch,'loop.wav'),padded);
    const encoded = join(scratch,'loop.ogg');
    if (existsSync(encoded)) rmSync(encoded);
    run(vlc,['-I','dummy','--quiet','--ignore-config','--no-one-instance','--no-media-library',
      '--no-video','--sout','#transcode{acodec=vorb,ab=112,channels=2,samplerate=44100}:std{access=file,mux=ogg,dst=loop.ogg}',
      join(scratch,'loop.wav'),'vlc://quit'],scratch);
    writeFileSync(temp,finishVlcStream(readFileSync(encoded),bytes/4));
  }
  renameSync(temp,join(dir,id+'.ogg'));
  console.log(id+'.ogg');
}

const scratch = mkdtempSync(join(dir,'vorbis-'));
try {
  const ids = process.argv.slice(2);
  for (const id of ids.length ? ids : Object.keys(pieces)) {
    if (!Object.hasOwn(pieces,id)) throw Error('Unknown score ' + id);
    encode(id,scratch);
  }
} finally {
  rmSync(scratch,{recursive:true,force:true});
}
