// Original scores and mono instrument patches. Run with Node.js. No samples or packages.
import { mkdirSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { join } from 'node:path';

const output = fileURLToPath(new URL('../assets/audio/', import.meta.url));
const rate = 22050;
const tau = 2 * Math.PI;
const { sin, exp } = Math;
let seed = 240321;
function noise() {
  seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0;
  return seed / 2147483648 - 1;
}

// The score is in concert MIDI pitch. The three arrays for each piece give
// chord voicings, the written melody by bar, and its two alternating rhythms.
const scores = {
  cite: {
    bpm: 84, beats: 3, lead: 'celesta', bed: 'strings',
    harmony: ['50 57 62 66','47 54 62 69','43 55 59 66','45 57 61 64','54 57 62 69','52 55 59 66','45 55 62 64','45 57 61 67'],
    melody: ['66 69 73','71 66 64','67 71 74','73 69 64','69 74 78','76 71 67','69 64 62','61 64 69'],
    rhythm: [[0,.75,2],[.5,1.5,2.25]],
  },
  carte: {
    bpm: 102, beats: 4, lead: 'wood', bed: 'strings',
    harmony: ['48 55 64 69','50 57 65 69','46 53 62 67','48 55 64 67','45 52 60 67','53 57 62 69','43 53 59 64','43 55 62 65'],
    melody: ['67 72 69 76','74 69 65 67','70 74 79 77','76 72 67 64','69 72 67 71','74 77 76 69','71 76 74 67','65 62 67 71'],
    rhythm: [[0,1.5,2,2.75],[.5,1,2.5,3.5]],
  },
  academie: {
    bpm: 72, beats: 3, lead: 'box', bed: 'choir',
    harmony: ['52 59 62 66','48 55 59 66','50 57 60 65','47 54 62 65','52 55 59 66','45 55 60 64','48 54 59 62','47 54 57 63'],
    melody: ['71 66 67','71 74 78','77 72 69','74 71 65','67 71 78','76 72 67','66 71 74','69 63 66'],
    rhythm: [[.5,1.25,2],[0,1.75,2.5]],
  },
  recherche: {
    bpm: 80, beats: 3, lead: 'harp', bed: 'strings',
    harmony: ['50 57 64 65','53 60 64 69','52 58 62 67','45 55 61 64','46 53 57 64','43 53 58 62','52 55 62 65','45 52 58 61'],
    melody: ['69 76 77 72','69 64 72 76','74 70 67 70','73 69 64 67','65 69 76 77','74 70 65 62','67 74 77 74','70 64 61 64'],
    rhythm: [[0,.5,1.5,2.5],[.25,1,2,2.5]],
  },
  vallee: {
    bpm: 88, beats: 3, lead: 'wood', bed: 'choir',
    harmony: ['53 60 64 69','48 55 62 67','50 57 60 65','46 53 62 65','45 52 60 67','46 53 57 62','43 53 58 62','48 55 58 64'],
    melody: ['69 72 67','67 74 71','69 65 72','70 65 62','64 69 76','74 70 65','67 70 74','72 67 64'],
    rhythm: [[0,1,2.25],[.5,1.5,2]],
  },
  bataille: {
    bpm: 118, beats: 4, lead: 'strings', bed: 'wood',
    harmony: ['50 57 60 65','46 53 57 64','52 58 62 67','45 52 58 61','50 57 62 65','48 55 58 64','46 53 58 65','45 55 61 64'],
    melody: ['65 69 64 65','70 69 65 64','67 70 74 70','73 69 64 61','65 74 77 76','72 67 70 64','65 70 77 74','73 70 64 67'],
    rhythm: [[0,.75,2,3.5],[.5,1.5,2.25,3]],
  },
  siege: {
    bpm: 83, beats: 4, lead: 'wood', bed: 'choir',
    harmony: ['47 54 59 62','43 50 54 61','45 52 58 62','42 49 55 58','47 54 57 62','40 50 55 59','43 50 55 61','42 52 58 61'],
    melody: ['62 66 61','59 61 66','64 70 69','67 61 58','62 69 71','67 62 59','61 67 66','64 58 61'],
    rhythm: [[0,1.5,3.25],[.75,2.5,3]],
  },
};

function track(seconds, loop = false) {
  return { pcm: new Float32Array(Math.round(rate * seconds)), loop };
}

// Wrap the entirety of a note, including its release, into the next cycle.
function paint(track, start, length, sample) {
  const first = Math.round(start * rate);
  const count = Math.round(length * rate);
  for (let i = 0; i < count; i++) {
    const index = first + i;
    if (!track.loop && index >= track.pcm.length) break;
    track.pcm[index % track.pcm.length] += sample(i / rate);
  }
}

function note(track, voice, pitch, start, hold, gain) {
  const hz = 440 * 2 ** ((pitch - 69) / 12);
  const pluck = ['harp', 'celesta', 'box', 'bell'].includes(voice);
  const release = pluck ? .72 : .34;
  const attack = { strings: .13, wood: .054, choir: .20 }[voice] ?? .006;
  paint(track, start, hold + release, t => {
    const env = (1 - exp(-t * 3 / attack)) * exp(-6 * Math.max(0, t - hold) / release);
    const phase = tau * hz * t;
    const p = phase + .10 * sin(tau * 4.7 * t) * Math.min(1, t * 5);
    let wave;
    switch (voice) {
      case 'harp':
        wave = exp(-2.8*t) * (sin(phase) + .43*exp(-4*t)*sin(2*phase) + .21*exp(-7*t)*sin(3*phase));
        break;
      case 'box': case 'celesta': case 'bell': {
        const ratio = { box: 3.03, celesta: 2.98, bell: 2.41 }[voice];
        wave = exp(-(voice === 'bell' ? 1.3 : 2.6)*t) * (sin(phase) + .40*exp(-4*t)*sin(ratio*phase) + .17*exp(-5*t)*sin(4.14*phase));
        break;
      }
      case 'wood':
        wave = .85*sin(p) + .21*sin(3*p) + .08*sin(2*p) + .018*noise()*exp(-9*t);
        break;
      case 'strings':
        wave = (.65*sin(p) + .25*sin(2*p) + .12*sin(3*p) + .07*sin(4*p) + .32*sin(phase*1.0016)) * (.96 + .04*sin(tau*2.7*t));
        break;
      case 'choir':
        wave = .74*sin(p) + .19*sin(phase*.998) + .17*sin(3*p) + .11*sin(5*p) + .06*sin(6*p);
        break;
    }
    return wave * env * gain;
  });
}

function drum(track, start, hz, gain, length = .35) {
  paint(track, start, length, t => gain * (1-exp(-t*450)) * exp(-7*t/length) *
    (sin(tau*(hz*t + 1.4*(1-exp(-33*t)))) + .3*sin(tau*hz*1.56*t) + .22*noise()*exp(-70*t)));
}

function room(track, wet) {
  const dry = track.pcm.slice();
  for (const [seconds, gain] of [[.031,.54],[.053,.42],[.079,.32],[.113,.26],[.157,.19],[.217,.13],[.293,.085],[.377,.046]]) {
    const offset = Math.round(seconds * rate);
    let filtered = 0;
    for (let i = 0; i < dry.length; i++) {
      const source = i - offset;
      const x = source >= 0 ? dry[source] : (track.loop ? dry[dry.length + source] : 0);
      filtered += .43 * (x - filtered);
      track.pcm[i] += filtered * gain * wet;
    }
  }
}

function compose(id, score) {
  const beat = 60 / score.bpm;
  const piece = track(beat * score.beats * score.harmony.length, true);
  const martial = id === 'bataille' || id === 'siege';
  for (let bar = 0; bar < score.harmony.length; bar++) {
    const start = bar * beat * score.beats;
    const chord = score.harmony[bar].split(' ').map(Number);
    const melody = score.melody[bar].split(' ').map(Number);
    const times = score.rhythm[bar % 2];
    chord.forEach((pitch, i) => note(piece, score.bed, pitch, start + .017*i, beat*(score.beats-.25), i ? .060 : .098));
    const steps = martial ? score.beats*2 : score.beats;
    for (let i = 0; i < steps; i++) {
      const pitch = chord[[0,2,1,3,1,2,3,1][i]];
      note(piece, 'harp', pitch + (i % 3 === 1 ? 12 : 0), start + beat*score.beats*i/steps, beat*.72, i === 0 ? .18 : .12);
    }
    melody.forEach((pitch, i) => {
      const voice = id === 'vallee' && bar % 2 ? 'celesta' : score.lead;
      const hold = ((times[i+1] ?? score.beats) - times[i]) * beat * .83;
      note(piece, voice, pitch, start + times[i]*beat, hold, .26 * (i % 2 ? .86 : 1));
    });
    if (martial) {
      drum(piece, start, id === 'siege' ? 91 : 118, .32);
      drum(piece, start + beat*(id === 'siege' ? 2.75 : 2), 155, .21);
      if (bar % 2) drum(piece, start + beat*3.5, 194, .13);
    } else if (bar === 3 || bar === 7) {
      note(piece, 'bell', chord[2]+12, start + beat*.15, 1.35, .065);
    }
  }
  room(piece, .29);
  return piece;
}

function cadence(win) {
  const piece = track(win ? 4.4 : 4.8);
  const phrase = win ? [66,73,71,78,76,74] : [69,65,66,62,59];
  const times = win ? [0,.28,.66,1.02,1.38,1.98] : [0,.58,1.31,1.85,2.56];
  phrase.forEach((p, i) => note(piece, win ? 'celesta' : 'wood', p, times[i], i+1 === phrase.length ? .98 : .46, .28));
  const chords = win ? [[50,57,66],[55,59,64],[50,57,62,66]] : [[50,57,65],[46,53,62],[47,54,59,62]];
  chords.forEach((chord, i) => chord.forEach((p,j) => note(piece, 'strings', p, i*(win ? .98 : 1.28)+.018*j, i===2 ? 1.25 : .85, .09)));
  room(piece, .36);
  return piece;
}

function atmosphere(id) {
  const bed = track(id === 'ville' ? 12 : 9, true);
  let low = 0, middle = 0;
  // Filter warm-up and a short overlap remove the artificial noise boundary.
  const overlap = Math.round(.15*rate);
  const tail = new Float32Array(overlap);
  for (let i = 0; i < bed.pcm.length + overlap; i++) {
    const x = noise();
    low += .027*(x-low);
    middle += .13*(x-middle);
    const phase = tau*i/bed.pcm.length;
    const y = (.64+.24*sin(phase)+.10*sin(3*phase+.3)) *
      (id === 'feu' ? low+.14*middle : .8*low+.17*middle);
    if (i < bed.pcm.length) bed.pcm[i] = y;
    else tail[i-bed.pcm.length] = y;
  }
  for (let i=0; i<overlap; i++) bed.pcm[i] = tail[i]*(1-i/overlap)+bed.pcm[i]*i/overlap;
  if (id === 'oiseaux') {
    for (const start of [.47,.69,2.8,3.12,6.32,7.56]) {
      const hz = 1500 + noise()*270;
      paint(bed, start, .20, t => .18*sin(Math.PI*t/.20)**2 * sin(tau*(hz*t+2100*t*t) + 2*sin(tau*19*t)));
    }
  } else if (id === 'ville') {
    for (let i=0; i<29; i++) {
      const hz = 126 + 49*noise();
      const duration = .42+.13*noise();
      paint(bed, i*.41, duration, t => .033*sin(Math.PI*t/duration)**2 * (sin(tau*hz*t*2)+.55*sin(tau*hz*t*5)));
    }
    note(bed,'bell',71,8.3,1.5,.047);
  } else if (id === 'feu') {
    for (let i=0; i<110; i++) {
      const start = (noise()+1)*4.5;
      paint(bed,start,.075,t => .34*noise()*exp(-t*130)*(1-exp(-t*950)));
    }
  }
  return bed;
}

// notes: [delay in seconds, MIDI pitch]. Each gesture has its own contour.
const gestures = {
  bouton: ['harp', [[0,79]], .07],
  ouverture: ['box', [[0,67],[.075,74]], .18],
  fermeture: ['harp', [[0,72],[.064,65]], .13],
  chantier_lance: ['wood', [[0,55],[.13,62]], .12],
  chantier_termine: ['celesta', [[0,62],[.11,69],[.24,73]], .29],
  ressources: ['harp', [[0,71],[.08,76],[.17,78]], .19],
  habitant: ['wood', [[0,67],[.14,71],[.26,69]], .21],
  recherche_terminee: ['box', [[0,66],[.12,73],[.31,78],[.49,76]], .32],
  forge: ['bell', [[.014,54],[.16,83],[.24,88],[.31,90]], .14],
  caravane: ['bell', [[0,69],[.13,76],[.37,73]], .22],
  frappe: ['harp', [[.015,47]], .09],
  sort: ['celesta', [[0,62],[.053,69],[.11,78],[.19,83]], .19],
  alerte: ['wood', [[0,61],[.22,61],[.49,55]], .20],
  victoire: ['harp', [[0,62],[.10,69],[.21,78]], .24],
  defaite: ['wood', [[0,65],[.15,59]], .22],
};
function gesture(id, [voice, notes, hold]) {
  const piece = track(notes.at(-1)[0]+hold+.89);
  for (const [start, pitch] of notes) note(piece, voice, pitch, start, hold, .3);
  if (id === 'forge' || id === 'frappe') drum(piece, 0, id === 'forge' ? 480 : 149, .62, .16);
  room(piece, .16);
  return piece;
}

let total = 0;
function write(folder, id, piece, peak) {
  const dir = join(output, folder);
  mkdirSync(dir, {recursive:true});
  const samples = piece.pcm;
  const buffer = Buffer.alloc(44 + samples.length*2 + (piece.loop ? 68 : 0));
  buffer.write('RIFF'); buffer.writeUInt32LE(buffer.length-8,4); buffer.write('WAVEfmt ',8);
  buffer.writeUInt32LE(16,16); buffer.writeUInt16LE(1,20); buffer.writeUInt16LE(1,22);
  buffer.writeUInt32LE(rate,24); buffer.writeUInt32LE(rate*2,28);
  buffer.writeUInt16LE(2,32); buffer.writeUInt16LE(16,34);
  buffer.write('data',36); buffer.writeUInt32LE(samples.length*2,40);
  let max = 0;
  for (const x of samples) max = Math.max(max, Math.abs(x));
  for (let i=0; i<samples.length; i++) {
    const fade = piece.loop ? 1 : Math.min(1, (samples.length-1-i)/(.035*rate));
    buffer.writeInt16LE(Math.round(32767 * samples[i]/max * peak * fade), 44+2*i);
  }
  if (piece.loop) {
    const pos = 44+samples.length*2;
    buffer.write('smpl',pos); buffer.writeUInt32LE(60,pos+4);
    buffer.writeUInt32LE(Math.round(1e9/rate),pos+16);
    buffer.writeUInt32LE(60,pos+20); buffer.writeUInt32LE(1,pos+36);
    buffer.writeUInt32LE(samples.length-1,pos+56);
  }
  writeFileSync(join(dir,id+'.wav'),buffer);
  total += buffer.length;
}
for (const [id,score] of Object.entries(scores)) write('musique',id,compose(id,score),.65);
write('musique','victoire',cadence(true),.65);
write('musique','defaite',cadence(false),.60);
for (const id of ['ville','vent','oiseaux','feu']) write('ambiance',id,atmosphere(id),.29);
for (const [id,patch] of Object.entries(gestures)) write('effets',id,gesture(id,patch),id==='bouton' ? .22 : .44);
console.log(`28 WAV · ${total} octets`);
