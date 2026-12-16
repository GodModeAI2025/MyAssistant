#!/usr/bin/env node
// Offline visual export from the trusted, local Lumi artwork. No browser, sound or network.
// NODE_PATH=... node Tools/MakeMotion.cjs [path-to-original-exports] [destination]
'use strict'
const fs = require('node:fs')
const path = require('node:path')
const vm = require('node:vm')
const sharp = require('sharp')
const { createCanvas, Image, Path2D } = require('@napi-rs/canvas')

const source = path.resolve(process.argv[2] || path.join(__dirname, '../../output'))
const destination = path.resolve(process.argv[3] || path.join(__dirname, '../Resources/Motion'))
const read = file => fs.readFileSync(path.join(source, 'Lumi-' + file + '.html'), 'utf8')
function section(text, from, until) {
  const start = text.indexOf(from)
  const end = text.indexOf(until, start)
  if (start < 0 || end < 0) throw Error('Missing drawing boundary ' + from + ' … ' + until)
  return text.slice(start, end)
}

// Only the drawing functions and their numeric curves enter this renderer.
// A real exit is drawn by the same rig as the performance. Keep the time of
// the pen, pages and number beads at the last authored stroke. Move limbs,
// eyes, ears and tail independently while the prop is being put away.
function withExit(source, squirrel) {
  function edit(key, replacement) {
    if (!source.includes(key)) throw Error('Rig anchor missing: ' + key)
    source = source.replace(key, replacement)
  }
  edit('function performanceData(t){', `
    let release=0, finish=0, prop=1;
    function performanceData(t){
      const d=poseData(t)
      if(!finish)return d
      for(const key in d)if(typeof d[key]==='number')d[key]*=1-release
      const beat=Math.sin(Math.PI*finish)**2
      d.close=Math.max(d.close,Math.exp(-(((finish-.45)/.112)**2)))
      d.nod+=beat*(11-15*finish)
      d.z+=beat*(activity===2?-.059:.046)
      d.y+=beat*(6-11*finish)
      d.raise+=3*beat
      return d
    }
    function poseData(t){`)
  edit('elapsed=nowSeconds=time;', `
    finish=out; release=ease((out-.05)/.84); prop=1-ease((out-.02)/.69);
    elapsed=nowSeconds=time;`)
  if (squirrel) {
    edit('still?1:ease(elapsed/.26)', 'still?1:prop*ease(elapsed/.26)')
    edit('think?-.19:-.035', 'think?-.19+.155*release:-.035')
    edit('if(think&&s<0)return', 'const handBack=(think&&s<0)||(working&&job>=3&&job<=6)')
    edit('if(working&&job>=3&&job<=6)return','if(handBack&&prop===1)return')
    edit('c.globalAlpha=1-out','c.globalAlpha=(1-out)*(handBack?1-prop:1)')
    edit('c.translate(-277,-199);c.drawImage(g.chin', 'c.globalAlpha=prop;c.rotate((1-prop)*.54);c.translate(-277,-199+54*(1-prop));c.drawImage(g.chin')
    edit('46*(1-age)+2-breath);c.globalAlpha=age', '46*(1-age)+2-breath);putAway(c);c.globalAlpha=age')
  } else {
    edit('const age=reduced?1:ease(elapsed/.26)', 'const age=reduced?1:prop*ease(elapsed/.26)')
    edit('const f=reduced?1:ease(elapsed/.3)', 'const f=reduced?1:ease(elapsed/.3)*(1-ease((finish-.3)/.43))')
    edit('c.translate(0,44*(1-age))', 'c.translate(0,44*(1-age));putAway(c)')
    edit('c.translate(pivot,324+4*sin(3*t+side))', 'putAway(c);c.translate(pivot,324+4*sin(3*t+side)+44*(1-prop))')
    edit('c.translate(370,327);c.rotate(-3.76', 'c.globalAlpha=prop;c.translate(370,327+39*(1-prop));c.rotate(-3.76-.86*(1-prop)')
  }
  // Sink the object between the paws; rotate it towards the belly. Feet
  // and body stay fixed to the wire. The blink overlaps the return of gaze.
  return `function putAway(c){
    if(!finish)return
    const a=1-prop
    c.translate(258,355+9*a)
    c.rotate(a*(activity===6?.19:activity===3?-.08:.065))
    c.scale(1-.24*a,1-.56*a)
    c.translate(-258,-355)
  }\n` + source
}

async function renderer(squirrel, shake) {
  const book = squirrel ? read('Eichhoernchen') : read(shake ? 'Schuetteln' : 'Gesten')
  const art = squirrel ? book.match(/const art='([^']+)'/)[1] : book.match(/const birdArt="([^"]+)"/)[1]
  const script = squirrel ? JSON.parse(section(book, 'parts=[', ';\nfunction switchTo').slice(6))[shake ? 2 : 0] : book
  // Skia applies the current transform when replacing pixel data. The original
  // canvas uses device coordinates for this operation. Avoid a second rotation.
  const text = script
    .replace('b.putImageData(dat,0,0)', 'b.resetTransform(); b.putImageData(dat,0,0)')
    // The eyes return to the start of a new line in a short saccade. The head
    // and pencil follow this continuous curve, without jumping at a modulo edge.
    .replace('p<1.38?glide(0,1.27):p<2.8?glide(1.4,2.7)',
             'p<1.18?glide(0,1.18):p<1.48?-glide(1.18,1.48):p<2.8?glide(1.48,2.7)')
    .replace('p<3.75?-1+2*ease((p%1.3-.08)/1.07)',
             'p<3.75?glide(.06,1.09)-2*fall(1.09,1.34)+2*fall(1.36,2.39)-2*fall(2.39,2.64)+2*fall(2.66,3.75)')
  const sheet = new Image()
  sheet.src = 'data:image/png;base64,' + art
  await sheet.decode()
  const canvas = createCanvas(shake ? 844 : 352, shake ? 1028 : 352)
  const ctx = canvas.getContext('2d')
  const globals = {
    canvas, ctx, Path2D, sheets: [sheet], reduced: false, stamp: 0, animal: 0,
    document: { createElement: () => createCanvas(512, 512) },
    PI: Math.PI, T: Math.PI * 2, sin: Math.sin, cos: Math.cos, abs: Math.abs
  }

  if (shake) {
    const code = [
      section(text, 'const sat=', 'const iconMap='),
      section(text, 'const ramp=', 'const audioSrc='),
      section(text, 'let index=0,local=', 'const voice='),
      'const startTimes=[0,4.8,9.2,14.1],total=19.2; phase="playing";',
      section(text, 'function talk(t)', "$('#watch').classList.toggle") + '}',
      section(text, 'function atTime(t)', 'function refresh('),
      '(time) => { atTime(time); draw(time*1000) }'
    ].join('\n')
    const draw = vm.runInNewContext(code, globals)
    const result = createCanvas(380, 463)
    const pen = result.getContext('2d')
    pen.imageSmoothingEnabled = true
    pen.imageSmoothingQuality = 'high'
    return t => {
      draw(t)
      pen.fillStyle = '#000'
      pen.fillRect(0, 0, 380, 463)
      pen.drawImage(canvas, 0, 0, 380, 463)
      return result
    }
  }

  const code = [
    section(text, 'const sat=', 'let ac=null'),
    section(text, 'function performanceData(t)', 'const jobs='),
    'const moods = Array(12).fill(0); let activity=0,mood=0,priorMood=0,elapsed=0,nowSeconds=0;',
    section(text, 'function expressions()', 'function speakPower()'),
    'const speakPower = () => 0;',
    '(time, job, expression, reset, out=0) => {',
    'activity=job; mood=priorMood=expression; elapsed=nowSeconds=time; trigger=job===0?.13:-99;',
    squirrel ? 'if(reset) tailLag=tailVelocity=priorSway=rigTime=0;' : '',
    // Include the extremes of the feather crest and squirrel tail. The
    // pivot is the point where both feet meet the wire, in canvas pixels.
    'ctx.clearRect(0,0,352,352); ctx.save();',
    'ctx.translate(176,333.52);ctx.scale(.914,.914);ctx.translate(-176,-333.52);',
    'ctx.scale(2.2,2.2); ctx.translate(-25.5,0);',
    (squirrel ? 'squirrel' : 'bird') + '(ctx,time*1000,151.6,0,false,false,false); ctx.restore(); }'
  ].join('\n')
  const draw = vm.runInNewContext(withExit(code, squirrel), globals)
  return (...args) => { draw(...args); return canvas }
}

// Independently decodable frames. The small offset table also permits a direct
// seek to another segment without decoding every earlier shake scene first.
function pack(frames) {
  const header = Buffer.alloc(8 + 4 * (frames.length + 1))
  header.write('LM02')
  header.writeUInt32LE(frames.length, 4)
  let pos = header.length
  frames.forEach((frame, i) => {
    header.writeUInt32LE(pos, 8 + 4*i)
    pos += frame.length
  })
  header.writeUInt32LE(pos, 8 + 4*frames.length)
  return Buffer.concat([header, ...frames])
}

const actions = [
  ['think', 2, 1, .20, 3.46],
  ['read', 3, 0, .13, 4.36],
  ['count', 4, 5, .15, 3.56],
  ['build', 5, 3, .11, 3.35],
  ['write', 6, 0, .12, 4.27],
  ['joy',   0, 2, .03, 1.37]
]

async function encode(canvas, quality) {
  const {width, height} = canvas
  const pixels = canvas.getContext('2d').getImageData(0,0,width,height).data
  const image = sharp(pixels, {raw: {width, height, channels: 4}})
  const options = {quality, mozjpeg: true, progressive: false}
  // watchOS ImageIO lacks the desktop WebP decoder. Use two baseline JPEGs
  // for transparent drawings and a single JPEG for the opaque shake scene.
  const rgb = await image.clone().removeAlpha().jpeg(options).toBuffer()
  const alpha = height === width
    ? await image.clone().extractChannel(3).jpeg({...options, quality: 82}).toBuffer()
    : Buffer.alloc(0)
  const length = Buffer.alloc(4)
  length.writeUInt32LE(rgb.length)
  return Buffer.concat([length, rgb, alpha])
}

async function generate(animal) {
  const folder = path.join(destination, animal)
  const extra = path.join(destination + 'Extra', animal)
  const squirrel = animal === 'squirrel'
  fs.mkdirSync(folder, {recursive: true})
  fs.mkdirSync(extra, {recursive: true})
  function save(name, frames) {
    // The Watch needs every other drawing. The iPhone interleaves both files.
    for (const [phase, dir] of [folder, extra].entries()) {
      const selected = frames.filter((_, i) => i % 2 === phase)
      const bytes = pack(selected)
      fs.writeFileSync(path.join(dir, name + '.lumi'), bytes)
      console.log(animal, name, phase, selected.length, bytes.length)
    }
  }
  const task = await renderer(squirrel, false)
  for (const [name, job, mood, start, end] of actions) {
    const frames = []
    const count = 2 * ({read:81, build:93, write:84}[name] ?? 74)
    const steps = Math.ceil(60 * (end-start)/(count-1))
    for (let k=0; k<=(count-1)*steps; k++) {
      const t = start + (end-start)*k/((count-1)*steps)
      const image = task(t, job, mood, k === 0)
      if (k % steps === 0) frames.push(await encode(image, 84))
    }
    for (let k=1; k<=32; k++) {
      const out = k/32
      const time = end + .16 * (1-(1-out)**3)
      frames.push(await encode(task(time, job, mood, false, out), 84))
    }
    save(name, frames)
  }
  const reaction = await renderer(squirrel, true)
  const frames = []
  for (let k=0; k<1152; k++) {
    const image = reaction(k/60)
    frames.push(await encode(image, 82))
  }
  save('shake', frames)
}

;(async () => {
  for (const animal of ['bird', 'squirrel']) await generate(animal)
})().catch(error => {
  console.error(error.stack.slice(0, 800))
  process.exitCode = 1
})
