#!/usr/bin/env node
// Recreate the offline watch clips from the original HTML studies using Node and ffmpeg.
const { readFileSync, writeFileSync, mkdirSync } = require('node:fs');
const { execFileSync } = require('node:child_process');
const { join } = require('node:path');
const assert = require('node:assert/strict');

const resources = join(__dirname, '../Resources');
const folder = join(resources, 'Audio');
mkdirSync(folder, { recursive: true });

function study(name) {
  return readFileSync(join(__dirname, '../../output', 'Lumi-' + name + '.html'), 'utf8');
}
function data(html, name) {
  const declaration = html.split('\n').find(line => line.startsWith('const ' + name + '='));
  assert(declaration, 'Missing ' + name);
  return JSON.parse(declaration.slice(declaration.indexOf('=') + 1).replace(/;$/, ''));
}
function mp3(url) {
  const prefix = 'data:audio/mpeg;base64,';
  assert(url.startsWith(prefix), 'Expected an embedded MP3');
  return Buffer.from(url.slice(prefix.length), 'base64');
}
function ffmpeg(args, input) {
  return execFileSync('ffmpeg', ['-loglevel', 'error', '-xerror', '-y', ...args], {
    input, maxBuffer: 8 * 1024 * 1024
  });
}

// A 40 Hz envelope from the actual decoded files, including the safety margins.
// Quiet consonants must register, but the mouth should still close between words.
function envelope(file) {
  const raw = ffmpeg(['-i', file, '-ac', '1', '-ar', '24000', '-f', 's16le', 'pipe:1']);
  const rms = [];
  for (let offset = 0; offset < raw.length; offset += 1200) {
    const end = Math.min(offset + 1200, raw.length);
    let sum = 0;
    for (let i = offset; i < end; i += 2) sum += raw.readInt16LE(i) ** 2;
    rms.push(Math.sqrt(2 * sum / (end - offset)) / 32768);
  }
  const ref = [...rms].sort((a, b) => a - b)[Math.floor(rms.length * 0.96)];
  assert(ref > 0, 'Empty audio in ' + file);
  const values = rms.map(v => Math.min(1, Math.max(0, v / ref - 0.017) ** 0.58));
  return values.map((v, i) => {
    const smooth = v * 0.62 + (values[i - 1] || 0) * 0.22 + (values[i + 1] || 0) * 0.16;
    return Math.round(100 * smooth) / 100;
  });
}

const levels = {};
function render(name, source, cue) {
  const file = join(folder, name + '.mp3');
  if (cue) {
    const start = Math.round((cue.start - 0.08) * 24000);
    const end = Math.round((cue.end + 0.12) * 24000);
    assert(end <= source.length / 2);
    const filters = [
      'afade=t=in:d=0.012', 'afade=t=out:st=' + ((end - start) / 24000 - 0.02) + ':d=0.02'
    ];
    ffmpeg(['-f', 's16le', '-ar', '24000', '-ac', '1', '-i', 'pipe:0', '-af', filters.join(','),
      '-c:a', 'libmp3lame', '-b:a', '128k', file], source.subarray(start * 2, end * 2));
  } else {
    writeFileSync(file, mp3(source));
  }
  levels[name] = envelope(file);
  console.log(name + '.mp3', cue?.text || '');
}

const tracks = data(study('Lebendig'), 'tracks');
for (const language of ['en', 'es']) {
  const track = tracks[language + '0'];
  const pcm = ffmpeg(['-i', 'pipe:0', '-ac', '1', '-ar', '24000', '-f', 's16le', 'pipe:1'], mp3(track.src));
  assert.equal(track.cues.length, 6);
  track.cues.forEach((cue, i) => {
    assert(cue.start >= (track.cues[i - 1]?.end || 0) + 0.08);
    assert(cue.end + 0.12 <= (track.cues[i + 1]?.start || track.duration));
    render(language + i, pcm, cue);
  });
}

const gestures = study('Gesten');
render('prompt', data(gestures, 'voiceBank')[0].url);
const warm = data(study('Stimmen'), 'samples')[0];
for (const [name, id] of Object.entries({ pack: 3, adapter: 4, practice: 6, tell: 5 })) {
  render(name, warm[id].url);
}
render('bird', data(gestures, 'softWing'));
const squirrel = study('Eichhoernchen');
const wing = squirrel.match(/const softWing='(data:audio\/mpeg;base64,[A-Za-z0-9+/=]+)'/);
assert(wing, 'Missing tail sound');
render('squirrel', wing[1]);
writeFileSync(join(folder, 'levels.json'), JSON.stringify(levels) + '\n');
