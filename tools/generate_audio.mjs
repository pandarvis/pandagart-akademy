// Cadences, ambiances et effets mono. Exécuter avec Node.js.
import { mkdirSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { join } from 'node:path';

const output = fileURLToPath(new URL('../assets/audio/', import.meta.url));
const rate = 22050;
const tau = 2 * Math.PI;
const { sin, exp } = Math;
// Reprendre la graine après les anciens thèmes pour reproduire les WAV conservés.
let seed = 3532814469;
function noise() {
  seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0;
  return seed / 2147483648 - 1;
}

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

// Motifs de bruitage : [départ en secondes, note MIDI], puis durée d'une note.
const gestures = {
  bouton: ['wood', [[0, 64]], .064],
  ouverture: ['pluck', [[0, 60], [.034, 67]], .073],
  fermeture: ['pluck', [[0, 64], [.032, 57]], .070],
  chantier_lance: ['wood', [[0, 48], [.11, 55]], .13],
  chantier_termine: ['bell', [[0, 57], [.095, 64], [.20, 69]], .20],
  ressources: ['pluck', [[0, 62], [.062, 67], [.13, 69]], .13],
  habitant: ['wood', [[0, 60], [.11, 64], [.21, 62]], .15],
  recherche_terminee: ['bell', [[0, 60], [.10, 67], [.23, 72], [.36, 71]], .23],
  forge: ['wood', [[0, 47], [.080, 54], [.16, 59]], .14],
  caravane: ['bell', [[0, 55], [.12, 62], [.29, 59]], .19],
  frappe: ['wood', [[0, 45]], .12],
  sort: ['bell', [[0, 57], [.055, 64], [.12, 69], [.19, 72]], .17],
  alerte: ['wood', [[0, 57], [.18, 57], [.38, 50]], .17],
  victoire: ['pluck', [[0, 57], [.10, 64], [.20, 69]], .21],
  defaite: ['wood', [[0, 59], [.15, 53]], .22],
};

const timbres = {
  wood: { attack: .009, decay: 2.8, second: .08, third: .16 },
  bell: { attack: .014, decay: 1.7, second: .19, third: .055 },
  pluck: { attack: .008, decay: 2.2, second: .24, third: .04 },
};

function gesture([voice, notes, duration]) {
  const piece = track(notes.at(-1)[0] + duration);
  const { attack, decay, second, third } = timbres[voice];
  for (const [start, pitch] of notes) {
    const hz = 440 * 2 ** ((pitch - 69) / 12);
    paint(piece, start, duration, t => {
      const phase = tau * hz * t;
      const progress = t / duration;
      const rise = sin(Math.PI / 2 * Math.min(1, t / attack)) ** 2;
      const tail = sin(Math.PI / 2 * Math.min(1, (1 - progress) / .32)) ** 2;
      const wave = sin(phase) + second * exp(-2 * progress) * sin(2 * phase)
        + third * exp(-4 * progress) * sin(3 * phase);
      return rise * tail * exp(-decay * progress) * wave;
    });
  }
  return piece;
}

function biquad([b0, b1, b2, a1, a2]) {
  let z1 = 0, z2 = 0;
  return x => {
    const y = b0 * x + z1;
    z1 = b1 * x - a1 * y + z2;
    z2 = b2 * x - a2 * y;
    return y;
  };
}

// long : son de plus d'une seconde (carillon). Sa sonie est réglée sur sa fenêtre de 400 ms la plus forte,
// pour ne pas dépasser l'instant le plus fort des effets courts ; la crête suit le même plafond.
function masterEffect(piece, frequent, long = false) {
  // Passe-bas à un pôle, environ 3,8 kHz à -3 dB à cette fréquence d'échantillonnage.
  const alpha = 1 - exp(-tau * 3500 / rate);
  // Pondération K BS.1770 adaptée à 22 050 Hz.
  const shelf = biquad([1.48120671, -2.18362681, .86826221, -1.34719967, .51304179]);
  const lowCut = biquad([.99460674, -1.98921348, .99460674, -1.97839774, .97851458]);
  let low = 0, peak = 0, energy = 0;
  const window = Math.min(Math.round(.4 * rate), piece.pcm.length);
  const weighted = new Float64Array(piece.pcm.length);
  for (let i = 0; i < piece.pcm.length; i++) {
    low += alpha * (piece.pcm[i] - low);
    piece.pcm[i] = low;
    peak = Math.max(peak, Math.abs(low));
    weighted[i] = lowCut(shelf(low)) ** 2;
    energy += weighted[i];
  }
  // Les signaux isolés durent moins de 3 s. Mesurer leur durée utile sans silence ajouté.
  let lufs = -.691 + 10 * Math.log10(energy / piece.pcm.length);
  if (long) {
    let sum = 0, loudest = 0;
    for (let i = 0; i < weighted.length; i++) {
      sum += weighted[i] - (i >= window ? weighted[i - window] : 0);
      if (i >= window - 1) loudest = Math.max(loudest, sum);
    }
    lufs = -.691 + 10 * Math.log10(loudest / window);
  }
  const target = frequent ? -30.05 : -24.05;
  const ceiling = 10 ** ((frequent ? -18.1 : -12.1) / 20);
  const gain = Math.min(10 ** ((target - lufs) / 20), ceiling / peak);
  for (let i = 0; i < piece.pcm.length; i++) piece.pcm[i] *= gain;
}

let total = 0;
function write(folder, id, piece, peak = null) {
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
  if (peak !== null) {
    for (const x of samples) max = Math.max(max, Math.abs(x));
  }
  for (let i=0; i<samples.length; i++) {
    const fade = piece.loop ? 1 : Math.min(1, (samples.length-1-i)/(.035*rate));
    const pcm = peak === null ? 32767 * samples[i] : 32767 * samples[i]/max * peak * fade;
    buffer.writeInt16LE(Math.round(pcm), 44+2*i);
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
const effectsOnly = process.argv.includes('--effets');
// Trois cloches douces (sol, si, ré) pour le passage d'âge. Le bourdon, la tierce mineure et la
// nominale décroissent à des vitesses distinctes après le choc d'un battant feutré. Kévin trouvait
// les anciens bruitages stridents : partiels aigus allégés (le 4,19 disparaît), attaque de 24 ms,
// saturation légère, et l'instant le plus fort du carillon ne dépasse pas celui des autres effets.
const chime = track(2.1);
for (const [start, hz, gain] of [[0,392,1],[.40,493.88,.8],[.86,587.33,.7]]) {
  const duration = 2.1 - start;
  paint(chime, start, duration, t => {
    const attack = Math.min(1, t / .024) ** 2;
    const tail = Math.min(1, (duration - t) / .3);
    let bell = 0;
    for (const [ratio, weight, damping] of [[.5,.42,1.5],[1,.65,1.9],[1.196,.24,2.4],[1.51,.12,4.5],[2.013,.13,4.2],[2.73,.04,8]]) {
      bell += weight * exp(-t*damping) * sin(tau*hz*ratio*t);
    }
    return gain * attack * tail * bell;
  });
}
// Les chocs simultanés gardent leur attaque sans imposer leur crête à toute la résonance.
for (let i = 0; i < chime.pcm.length; i++) chime.pcm[i] = Math.tanh(1.2 * chime.pcm[i]);
masterEffect(chime, false, true);
write('effets','carillon',chime);
if (process.argv.includes('--carillon')) process.exit(0);
if (!effectsOnly) {
  write('musique','victoire',cadence(true),.65);
  write('musique','defaite',cadence(false),.60);
  for (const id of ['ville','vent','oiseaux','feu']) write('ambiance',id,atmosphere(id),.29);
}
for (const [id, patch] of Object.entries(gestures)) {
  const piece = gesture(patch);
  masterEffect(piece, ['bouton', 'ouverture', 'fermeture'].includes(id));
  write('effets', id, piece);
}
console.log(`${Object.keys(gestures).length + (effectsOnly ? 0 : 6)} WAV · ${total} octets`);
