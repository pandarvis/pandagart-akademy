// BS.1770 K weighting at 44.1 kHz. Stereo channels have unit weight.
export const rate = 44100;
export const db = x => 20 * Math.log10(Math.max(1e-12, x));

function filter([b0, b1, b2, a1, a2]) {
  let z1 = 0, z2 = 0;
  return x => {
    const y = b0 * x + z1;
    z1 = b1 * x - a1 * y + z2;
    z2 = b2 * x - a2 * y;
    return y;
  };
}

export function measure(channels) {
  const hop = rate / 10;
  const energy = new Float64Array(Math.floor(channels[0].length / hop));
  let peak = 0, seam = 0, localSlope = 0;
  for (const pcm of channels) {
    const shelf = filter([1.53084123, -2.650979995, 1.16907908, -1.66365511, .71259543]);
    const lowCut = filter([1, -2, 1, -1.98916967, .98919904]);
    let sum = 0, count = 0, block = 0;
    for (let i = 0; i < pcm.length; i++) {
      const sample = pcm[i];
      peak = Math.max(peak, Math.abs(sample));
      const weighted = lowCut(shelf(sample));
      sum += weighted * weighted;
      if (++count === hop) {
        energy[block++] += sum / hop;
        count = 0;
        sum = 0;
      }
    }
    seam = Math.max(seam, Math.abs(pcm[0] - pcm.at(-1)));
    for (let i = 1; i < 442; i++) {
      localSlope = Math.max(localSlope, Math.abs(pcm[i] - pcm[i-1]),
        Math.abs(pcm.at(-i) - pcm.at(-i-1)));
    }
  }
  const blocks = [];
  for (let i = 3; i < energy.length; i++) {
    const power = (energy[i] + energy[i-1] + energy[i-2] + energy[i-3]) / 4;
    if (power > 10 ** ((-70 + .691) / 10)) blocks.push(power);
  }
  const mean = values => values.reduce((a, b) => a+b, 0) / values.length;
  const gate = mean(blocks) / 10;
  const lufs = -.691 + 10 * Math.log10(mean(blocks.filter(p => p > gate)));
  return { lufs, peak, seam, localSlope };
}
