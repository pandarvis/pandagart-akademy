import { mkdirSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { join } from 'node:path';
import { pieces } from './partition.mjs';
import { measure, db, rate } from './mesure.mjs';

const out = fileURLToPath(new URL('../../.godot/audio-composition/', import.meta.url));
const tau = 2 * Math.PI;
const size = 4096;
const patches = {
  bass:  { harmonics: [1,.51,.28,.14,.12,.08,.04], attack: .16, release: .40, pan: 0 },
  viola: { harmonics: [.78,.62,.34,.19,.15,.22,.11,.08,.046,.03], attack: .14, release: .31, pan: -.14 },
  silk:  { harmonics: [1,.46,.31,.11,.16,.09,.04], attack: .46, release: .86, pan: .30 },
  flute: { harmonics: [1,.30,.11,.037,.026], attack: .086, release: .23, pan: .12 },
  harp:  { harmonics: [1,.43,.20,.14,.08,.04], attack: .007, release: .92, pan: -.33, decay: 1.5 },
  keys:  { harmonics: [1,.36,.15,.06], attack: .012, release: 1.10, pan: -.18, decay: 1.22 },
  glass: { harmonics: [1,.11,.025], attack: .014, release: 1.35, pan: .27, decay: 1.32 },
  drum:  { harmonics: [1,.19,.09], attack: .011, release: .32, pan: -.04, decay: 6.5 },
};

function table(partials) {
  return Float64Array.from({ length: size+1 }, (_, i) =>
    partials.reduce((sum, h, k) => sum + h * Math.sin(tau*i*(k+1)/size), 0));
}
const sine = table([1]);
for (const patch of Object.values(patches)) patch.wave = table(patch.harmonics);
function lookup(wave, phase) {
  const i = Math.floor(phase);
  const j = i & (size-1);
  return wave[j] + (phase-i)*(wave[j+1]-wave[j]);
}
function midi(note) {
  const m = /^([A-G])([b#]?)(\d)$/.exec(note);
  if (!m) throw Error('Invalid pitch ' + note);
  return 12*(1+Number(m[3])) + {C:0,D:2,E:4,F:5,G:7,A:9,B:11}[m[1]]
    + ({b:-1,'#':1}[m[2]] ?? 0);
}
function human(seed) {
  return () => {
    seed = (Math.imul(seed,1664525) + 1013904223) >>> 0;
    return seed / 4294967296;
  };
}

function play(channels, name, pitch, start, hold, gain, random, panOffset = 0) {
  const p = patches[name];
  const hz = 440 * 2 ** ((pitch-69 + (random()-.5)*.045)/12);
  const step = size * hz / rate;
  const pan = p.pan + panOffset + (random()-.5)*.09;
  const angle = (1+pan)*Math.PI/4;
  const left = gain*Math.cos(angle), right = gain*Math.sin(angle);
  const n = channels[0].length;
  let at = (Math.round((start+.005+random()*.012)*rate)+n)%n;
  const gate = Math.round(hold*rate);
  const length = gate+Math.round(p.release*rate);
  const attack = 1-Math.exp(-3.4/(rate*p.attack));
  const release = Math.exp(-8/(rate*p.release));
  const decay = Math.exp(-(p.decay ?? 0)/rate);
  const transientDecay = Math.exp(-(name === 'glass' ? 2.7 : 6.2)/rate);
  const vibratoStep = size*(4.4+.62*random())/rate;
  const wobble = name === 'flute' ? .0021 : .0027;
  const plucked = Boolean(p.decay);
  const ratio = { glass: 2.714, keys: 3.987, harp: 4.009, drum: 1.583 }[name] ?? 2;
  const ring = { glass: .43, keys: .25, harp: .17, drum: .42 }[name] ?? .045;
  const phaseOrigin = random()*size;
  const bow = name === 'silk' ? .33 : .10;
  let phase = 0, env = 0, tail = 1, transient = 1, air = 0, noiseState = Math.floor(random()*4294967296);
  for (let i = 0; i < length; i++) {
    if (i < gate) env += (1-env)*attack;
    else env *= release;
    const lfo = lookup(sine, phaseOrigin+i*vibratoStep);
    phase += step * (plucked ? 1 : 1 + wobble*lfo*(1-transient));
    const second = plucked ? 0 : bow*lookup(p.wave, phase*1.00165+phaseOrigin);
    let body = lookup(p.wave, phase) + second;
    body += ring*transient*lookup(sine, ratio*phase + (name === 'drum' ? 256*(1-transient) : 0));
    if (name === 'flute' || name === 'viola' || name === 'drum') {
      noiseState = (Math.imul(noiseState,1664525)+1013904223) >>> 0;
      air += .34*(noiseState/2147483648-1-air);
      body += air*(name === 'drum' ? .28*transient : .022+.075*transient);
    }
    const breath = plucked ? 1 : .86+.10*Math.sin(Math.PI*i/length)+.04*lfo;
    const x = body*env*tail*breath;
    channels[0][at] += left*x;
    channels[1][at] += right*x;
    if (++at === n) at = 0;
    transient *= transientDecay;
    tail *= decay;
  }
}

// Each pair gives a beat and a string of the harp (0 is the bass).
const figures = {
  cite: [[[0,0],[.75,1],[1.5,2],[2.5,1],[3,3]], [[0,0],[1,2],[1.75,1],[2.5,3]]],
  academie: [[[.5,1],[1.75,2]], [[0,0],[1.5,2],[2.5,1]]],
  recherche: [[[0,1],[.5,2],[1.25,3],[2.25,1]], [[.25,2],[1,1],[2,3]]],
  carte: [[[0,0],[1,1],[2.5,2],[3,1]], [[0,0],[1.5,2],[2,1],[3.5,2]]],
  vallee: [[[0,0],[1.5,1],[2,2]], [[.5,1],[1,2],[2.5,3]]],
  bataille: [[[0,0],[.75,1],[1.5,2],[2,0],[2.75,1],[3.5,2]], [[0,0],[.5,1],[1.5,1],[2.25,2],[3,0]]],
  siege: [[[0,0],[2.5,1]], [[.75,1],[2,0],[3.25,2]]],
};

function orchestrate(id, { bars, beats, bpm }) {
  const beat = 60/bpm;
  const frames = Math.round(rate*bars.length*beats*beat);
  const channels = [new Float32Array(frames), new Float32Array(frames)];
  const random = human(931 + id.charCodeAt(0));
  for (const [bar, { chord, line, lead, intensity }] of bars.entries()) {
    const notes = chord.map(midi);
    const inPhrase = bar%8;
    const section = Math.floor(bar/8);
    const swell = intensity * (.90+.10*Math.sin(inPhrase*Math.PI/7));
    const place = (name, pitch, t, len, gain, pan = 0) =>
      play(channels, name, pitch, (bar*beats+t)*beat, len*beat,
        gain*swell*(.92+.14*random()), random, pan);
    place('bass', notes[0], 0, beats*(inPhrase === 7 ? .80 : .97), .215);
    // Let the middle voices enter separately. Leave the start and end of
    // alternate phrases exposed; repeat common tones through the reverb.
    place('silk', notes[1], .05, beats-.10, .086, -.37);
    if (inPhrase !== 7 || section%2) place('silk', notes[2], .16, beats-.22, .074, .1);
    if (section%3 === 1 && inPhrase >= 3) place('silk', notes[3], .44, beats-.53, .052);
    for (const [t, string] of figures[id][bar%2]) {
      if (inPhrase === 7 && t > beats*.62) continue;
      const pitch = notes[string] + (string === 0 ? 12 : 0);
      place('harp', pitch, t, .85, (string === 0 ? .24 : .17)*(id === 'siege' ? .75 : 1));
    }
    let t = 0;
    for (const token of line.split(/\s+/)) {
      const [note, duration = '1'] = token.split('/');
      const len = Number(duration);
      if (note !== '.') place(lead, midi(note), t, len*(lead === 'glass' ? .89 : .96), .32);
      t += len;
    }
    if ((inPhrase === 2 || inPhrase === 6) && section%3 !== 2) {
      // Short answering voice below the solo, with its own pickup and release.
      place(lead === 'viola' ? 'keys' : 'viola', notes[2]-12, beats*.53, .82, .15);
      place(lead === 'viola' ? 'keys' : 'viola', notes[1], beats-.47, 1.23, .135);
    }
    if (inPhrase === 4 && section%2 === 0 && id !== 'siege' && id !== 'bataille')
      place('glass', notes[2]+12, .35, 1.7, .093);
    if (id === 'bataille' || id === 'siege') {
      place('drum', id === 'siege' ? 39 : 44, .02, .38, .32);
      if (id === 'bataille' || bar%2) place('drum', 50, bar%2 ? 3.25 : 2, .28, .185);
    }
  }
  return channels;
}

function hall([left, right], wet) {
  // Four delay lines mixed by an orthogonal Hadamard matrix. Damping keeps
  // the glass clear; pre-roll of the cyclic send settles the room at bar 1.
  const lines = [1559,1901,2357,2801].map(n => new Float64Array(n));
  const cursor = [0,0,0,0], damp = [0,0,0,0];
  const warm = 4*rate;
  const endSend = [left.slice(-warm),right.slice(-warm)];
  for (let i = -warm; i < left.length; i++) {
    const l = i < 0 ? endSend[0][i+warm] : left[i];
    const r = i < 0 ? endSend[1][i+warm] : right[i];
    for (let j = 0; j < 4; j++) damp[j] += .35*(lines[j][cursor[j]]-damp[j]);
    const [a,b,c,d] = damp;
    lines[0][cursor[0]] = l + .355*(a+b+c+d);
    lines[1][cursor[1]] = r + .355*(a-b+c-d);
    lines[2][cursor[2]] = (l+r)*.5 + .355*(a+b-c-d);
    lines[3][cursor[3]] = (l-r)*.5 + .355*(a-b-c+d);
    if (i >= 0) {
      left[i] += wet*(a+c-d)*.44;
      right[i] += wet*(b+c+d)*.44;
    }
    for (let j=0; j<4; j++) if (++cursor[j] === lines[j].length) cursor[j]=0;
  }
}

function master(id) {
  const pcm = orchestrate(id, pieces[id]);
  hall(pcm, id === 'academie' ? .34 : .25);
  // The releases already continue through the join. Ease into the downbeat
  // with a short cosine; leave room for the Vorbis overlap at the very end.
  const radius = Math.round(.022*rate);
  const tailGuard = Math.round(.012*rate);
  for (const channel of pcm) {
    channel.fill(0,channel.length-tailGuard);
    for (let i=0; i<radius; i++) {
      const envelope = .5-.5*Math.cos(Math.PI*i/radius);
      channel[i] *= envelope;
      channel[channel.length-1-tailGuard-i] *= envelope;
    }
  }
  const stats = measure(pcm);
  const gain = Math.min(10**((-20.5-stats.lufs)/20), .68/stats.peak);
  const frames = pcm[0].length;
  const wav = Buffer.alloc(44+frames*4+68);
  wav.write('RIFF'); wav.writeUInt32LE(wav.length-8,4); wav.write('WAVEfmt ',8);
  wav.writeUInt32LE(16,16); wav.writeUInt16LE(1,20); wav.writeUInt16LE(2,22);
  wav.writeUInt32LE(rate,24); wav.writeUInt32LE(rate*4,28);
  wav.writeUInt16LE(4,32); wav.writeUInt16LE(16,34);
  wav.write('data',36); wav.writeUInt32LE(frames*4,40);
  for (let i=0; i<frames; i++) for (let ch=0; ch<2; ch++)
    wav.writeInt16LE(Math.round(pcm[ch][i]*gain*32767),44+4*i+2*ch);
  const smpl = 44+frames*4;
  wav.write('smpl',smpl); wav.writeUInt32LE(60,smpl+4);
  wav.writeUInt32LE(Math.round(1e9/rate),smpl+16);
  wav.writeUInt32LE(60,smpl+20); wav.writeUInt32LE(1,smpl+36);
  wav.writeUInt32LE(frames-1,smpl+56);
  writeFileSync(join(out,id+'.wav'), wav);
  console.log(id, (frames/rate).toFixed(3)+' s', (stats.lufs+db(gain)).toFixed(2)+' LUFS');
}

mkdirSync(out, { recursive: true });
const ids = process.argv.slice(2);
for (const id of ids.length ? ids : Object.keys(pieces)) {
  if (!Object.hasOwn(pieces,id)) throw Error('Unknown score ' + id);
  master(id);
}
