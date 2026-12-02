// Concert pitch. Each row is an eight-bar phrase. A dot is a rest.
// Durations after / are in beats, including the rests. Empty bars give the
// accompaniment the floor. The engine allows a held note across a bar line.
const chords = {
  F6: 'F2 C4 D4 A4', AmE: 'E2 C4 E4 A4', Bb9: 'Bb2 D4 F4 C5',
  Gm9: 'G2 Bb3 F4 A4', Dm9: 'D3 A3 F4 E5', C6: 'C3 G3 E4 A4',
  Cs: 'C3 G3 D4 F4', C7: 'C3 Bb3 E4 G4', Fa: 'A2 C4 F4 G4',
  BbL: 'Bb2 A3 D4 E4', Eb6: 'Eb3 Bb3 C4 G4', Ab: 'Ab2 C4 Eb4 G4',
  Cm: 'C3 Bb3 Eb4 G4', Gs: 'G2 D4 F4 A4', Dm: 'D3 A3 C4 F4',
  Em: 'E2 B3 D4 G4', A6: 'A2 E4 F#4 C#5', Am: 'A2 G3 C4 E4',
  D6: 'D3 A3 B3 F#4', G6: 'G2 B3 D4 E4', CM: 'C3 B3 E4 G4',
  Bm: 'B2 A3 D4 F#4', B7: 'B2 A3 D#4 F#4', Ds: 'D3 A3 C4 E4',
  E7: 'E2 D4 G#4 B4', Es: 'E2 B3 D4 A4', FM: 'F2 C4 E4 A4',
  As: 'A2 E4 G4 D5', A7: 'A2 G3 C#4 E4', Ebs: 'Eb3 Bb3 F4 Ab4',
};

function phrase(harmony, melody, lead, intensity) {
  const bars = harmony.split(' ');
  const lines = melody.split('|').map(s => s.trim());
  if (bars.length !== 8 || lines.length !== 8) throw Error('Expected eight bars');
  return bars.map((chord, i) => {
    if (!chords[chord]) throw Error('Unknown chord ' + chord);
    return { chord: chords[chord].split(' '), line: lines[i], lead, intensity };
  });
}

// La place. The phrase hangs on G above F before the third arrives.
const quay = 'F6 AmE Dm9 Fa Bb9 Gm9 Cs C7';
const lantern = './0.5 G4/1.5 A4/0.75 C5/0.75 | E5/2 D5/0.75 C5 | A4/2.5 ./0.5 G4 | F4/3 | ./1 D5/1.5 C5/0.5 Bb4 | A4/1 G4/2 | ./1 G4/0.5 A4/0.5 D5/1.5 | C5/2';
const river = 'BbL Fa Gm9 Dm9 Eb6 Bb9 Cs C6';
const windows = './1 F4/0.5 G4/0.5 A4/1.6 | C5/2 A4/1.5 | Bb4/1 D5/2 | E5/2.5 D5 | ./0.5 G5/2 F5/1 | D5/2 C5/1 | G4/2 F4 | E4/3';
const city = [
  phrase(quay, lantern, 'flute', .68),
  phrase(river, windows, 'viola', .83),
  phrase('Dm9 AmE Bb9 F6 Gm9 Fa BbL Cs', 'F5/2 E5 | C5/3 | ./2 D5/1.5 | A4/2 | Bb4/1 A4/1 F4 | G4/2.5 | E4/2 | G4/3', 'keys', .72),
  phrase('Eb6 Ab Cm Bb9 Gm9 Dm9 Cs C7', './1 G4/2 | Eb5/1 C5/2 | Bb4/2 G4 | F4/3 | ./0.5 A4/1 Bb4/0.5 D5/1.8 | F5/2 E5 | D5/2 G4 | Bb4/2', 'flute', .97),
  phrase(quay, './0.5 G4/1.5 A4 C5 | E5/1.5 G5/0.5 E5 | F5/2 E5 D5 | C5/3 | ./1 D5/2 F5/0.7 | A4/2 G4 | F4/2.5 | E4/2', 'viola', .85),
  phrase(river, 'D5/2 | C5/1.5 A4 | ./1 Bb4/1 G4 | F4/2.5 | ./2 G4/1 | F4/2 D4 | ./1 G4/1 D4/1.5 | E4/2', 'flute', .54),
].flat();

// The library. Alternating Dorian sixth and borrowed minor sixth above E.
const gallery = 'Em D6 CM Bm Am Em D6 Es';
const ink = './1 B4/0.75 F#4/1.2 | A4/1.5 ./0.5 E4 | G4/2.5 | ./0.5 D5/1.5 B4/0.8 | C5/2 | B4/1 G4/1.7 | ./1 F#4/1.5 | E4/2';
const academy = [
  phrase(gallery, ink, 'glass', .60),
  phrase('CM D6 Em A6 CM Am Bm B7', './0.5 E4/2 | F#4/2 A4/0.75 | B4/2 | C#5/2.5 | G4/1 B4/1.5 | C5/1.5 A4 | F#4/2 | D#4/2', 'viola', .80),
  phrase('Em Bm A6 Es FM G6 Am B7', 'G4/1.5 B4/0.75 | D5/2 | ./1 C#5/1.5 | B4/2 | A4/2.5 | G4 B4/1.75 | ./1 C5/1.5 | B4/2', 'flute', .73),
  phrase(gallery, './0.5 B4/1.5 F#4 | A4/2 D5/0.7 | E5/2.5 | ./1 F#5/1.5 | E5/2 C5 | B4/2 | A4 F#4/1.5 | E4/2', 'glass', .88),
  phrase('CM G6 Am Em D6 Am Es B7', 'G4/2.5 | ./2 D4 | E4/2 | G4/1.5 F#4 | ./0.5 A4/1.5 | E4/2 | ./1 B3/1.5 | D#4/1.5', 'viola', .50),
].flat();

const desk = [
  phrase('Am CM G6 Dm Am FM Ds Es', './1 E5/1 B4 | C5/1.5 G4 | D5/2 | F4 A4 | ./1 E5/1.5 | C5/2 | A4/0.5 G4/1.5 | B4/2', 'keys', .63),
  phrase('FM G6 Am Em Dm CM FM E7', 'A4/1.5 C5 | B4/2 | E5/1.5 G5/0.7 | D5/2 | ./0.5 F5/1.5 | E5/2 | C5 A4/1.6 | G#4/2', 'flute', .82),
  phrase('Am Em FM CM Dm Am Es E7', './1 B4 E5 | G4/2 | A4/2 | E4/2.5 | ./1 F4 A4/0.7 | C5/1.5 B4 | ./1 E4/1.5 | G#4/1.5', 'keys', .52),
].flat();

const road = [
  phrase('G6 D6 Em CM Am Em CM Ds', './0.5 B4/1.5 A4 G4 | D5/2 A4 | B4/1 E5/2 | G4/3 | ./1 A4 C5 B4 | G4/2 | E4/1.5 G4 | A4/2', 'flute', .75),
  phrase('Em Bm CM G6 Am D6 CM Ds', 'B4 D5/1.5 E5 | F#5/2 | E5/1.5 G5/1.5 | D5/2 | C5/1.5 A4 | F#4 A4/2 | G4/2 E4 | D4/2', 'viola', .92),
  phrase('G6 D6 Em CM D6 Am CM Ds', 'B4/2 A4 G4 | A4/2 | G4 B4/2 | E5/2 | ./1 D5 A4 | C5/2 | G4 E4/2 | A4/2', 'flute', .62),
].flat();
const meadow = [
  phrase('Bb9 F6 Eb6 BbL Cm Gm9 Eb6 Cs', 'F5/2 D5 | C5/2 | ./1 G4/1.5 | D5/2 | Eb5/1.5 G5/0.75 | F5/2 | G4/1.5 Bb4 | G4/2', 'flute', .69),
  phrase('Gm9 Dm9 Eb6 Bb9 Ab Cm Eb6 F6', 'Bb4/1.5 A4 | F4/2 | G4/1.5 Bb4 | C5/2 | ./0.5 Eb5/1.5 | G5/2 | Bb4/2 | A4/2', 'glass', .84),
  phrase('Bb9 Fa Gm9 Eb6 Cm BbL Ebs F6', './0.5 D5/2 | C5/1.5 A4 | Bb4/2 | G4/2 | ./1 Eb4 G4 | F4/2 | Bb4/1.5 G4 | A4/1.5', 'flute', .55),
].flat();
const skirmish = [
  phrase('Dm Bb9 Gm9 A7 Dm Fa BbL As', './0.5 A4/0.75 D5/1.5 C5 | Bb4/2 F4 | G4 A4/0.5 Bb4/1.5 | C#5/2 | D5/1.5 A4/1.5 | C5/2 | Bb4/1.5 E4 | G4/2', 'viola', .83),
  phrase('Gm9 Dm Eb6 A7 Bb9 Gm9 As A7', 'D5/2 Bb4 | A4 F4/2 | G4/1.5 Bb4 | C#5/2 | F5/2 D5 | Bb4/2 | G4/1.5 A4 | E4/2', 'flute', .96),
  phrase('Dm Fa Bb9 Gm9 Dm Eb6 As A7', 'A4 D5/2 | C5/2 | F4 Bb4/2 | A4/2 | F4/1.5 A4 | G4/2 | E4 G4/2 | C#4/2', 'viola', .72),
].flat();
const watch = [
  phrase('Cm Ab Ebs Gs Cm Bb9 Ab Gs', 'G4/3 | Eb4/2 | Bb4/1.5 Ab4 | G4/2.5 | ./1 Eb4/2 | F4/2 | C4/1.5 Eb4 | D4/2', 'viola', .75),
  phrase('Ab Cm Bb9 Gm9 Ab Ebs Cm Gs', './1 C5/2 | Bb4/2 G4 | D5/2 | Bb4/2 | Ab4/1.5 C5 | Eb5/2 | G4/2 Eb4 | D4/2', 'flute', .92),
  phrase('Cm Gm9 Ab Ebs Cm Ab Ebs Gs', 'Eb4/2 G4 | D4/2 | C4/2 | Bb3/2 | ./1 Eb4/2 | C4/2 | F4/2 | D4/2', 'viola', .61),
].flat();

export const pieces = {
  cite: { bpm: 80, beats: 4, bars: city },
  academie: { bpm: 60, beats: 3, bars: academy },
  recherche: { bpm: 72, beats: 3, bars: desk },
  carte: { bpm: 90, beats: 4, bars: road },
  vallee: { bpm: 66, beats: 3, bars: meadow },
  bataille: { bpm: 108, beats: 4, bars: skirmish },
  siege: { bpm: 72, beats: 4, bars: watch },
};
