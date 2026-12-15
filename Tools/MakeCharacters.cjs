// Exports the original local art and hand-keyed actions once at development time.
// The watch has no JavaScript engine, network dependency or HTML renderer.
const { chromium } = require('playwright')
const { pathToFileURL } = require('node:url')
const fs = require('node:fs')
const path = require('node:path')
const root = path.resolve(__dirname, '..')
const executablePath = process.env.CHROMIUM_EXECUTABLE_PATH
async function render(browser, animal, file) {
  const page = await browser.newPage()
  page.on('pageerror', err => { throw err })
  await page.addInitScript(() => { window.requestAnimationFrame = () => 0 })
  await page.goto(pathToFileURL(path.resolve(root,'..','output',file)).href)
  const frame = animal === 'bird' ? page.mainFrame() : await (await page.$('iframe')).contentFrame()
  const dest = path.resolve(root, 'Resources/Characters', animal)
  fs.mkdirSync(dest, {recursive:true})
  await frame.evaluate(async species => {
    await sheets[0].decode()
    const sq = species==='squirrel'
    const result = document.createElement('canvas')
    result.width=result.height=352
    const ctx2 = result.getContext('2d')
    const clear = () => { ctx2.save();ctx2.resetTransform();ctx2.clearRect(0,0,352,352);ctx2.restore() }
    // Clear just before drawing a layer, then return before the next one.
    window.isolate = (part, at) => {
      if (part === 'body' && at === 'head') return true
      if (part === 'head' && at === 'after') return true
      if (part === at || (part === 'body' && at==='tail')) clear()
      return false
    }
    const original = (sq ? squirrel : bird).toString()
    let source = original
    function inject(s, rep) {
      if(!source.includes(s))throw Error('Missing layer marker '+s)
      source=source.replace(s,rep)
    }
    const head = sq ? 'const tx=244+' : 'c.translate(260,254+nod);'
    const after = sq ? 'if(think){' : 'if(activity>=3&&activity<=6){'
    inject(head,"if(isolate(layer,'head'))return;"+head)
    inject(after,"if(isolate(layer,'after'))return;"+after)
    if(sq)inject('c.drawImage(g.hip,0,0)',"isolate(layer,'tail');c.drawImage(g.hip,0,0)")
    const part = eval('(layer)=>('+source+')')
    const base=performanceData
    let opts={}
    performanceData=t=>{
      let d=base(t)
      if(!opts.isFull) Object.assign(d,{shift:0,z:0,nod:0,raise:0,x:0,y:0,close:0,open:0,wide:0,focus:0,curious:0},opts)
      return d
    }
    window.capture=(type,options={})=>{
      opts=options
      // Changing dimensions empties any unbalanced save() stack from an isolated pass.
      result.width=352;ctx2.scale(2.2,2.2);ctx2.translate(-25.5,0)
      activity=opts.job??0;mood=priorMood=opts.mood??0;elapsed=opts.t??1.25
      nowSeconds=elapsed;trigger=opts.jump?.13:-99
      if(sq)tailLag=tailVelocity=priorSway=rigTime=0
      if(type==='tail'){
        rig ||= makeSquirrel()
        ctx2.drawImage(rig.tail,1,0,160,160)
      }else{
        part(type)(ctx2,elapsed*1000,151.6,0,false,false,!opts.isFull)
      }
      return result.toDataURL()
    }
    window.makeIcon=()=>{
      const icon=document.createElement('canvas')
      icon.width=icon.height=1024
      const c=icon.getContext('2d',{alpha:false})
      const shade=c.createRadialGradient(555,515,120,520,490,636)
      shade.addColorStop(0,'#42636a');shade.addColorStop(.7,'#162936');shade.addColorStop(1,'#0b1722')
      c.fillStyle=shade;c.fillRect(0,0,1024,1024)
      c.translate(-157,-117)
      c.scale(8.15,8.15)
      c.translate(-25.5,0)
      activity=0;elapsed=1.17;opts={open:.14,wide:.1,z:-.12}
      bird(c,0,151.6,0,false,false,true)
      return icon.toDataURL()
    }
  },animal)
  const put=(url,filename)=>fs.writeFileSync(filename,Buffer.from(url.split(',')[1],'base64'))
  async function save(name,part,options) {
    put(await frame.evaluate(([p,o])=>capture(p,o),[part,options]),path.join(dest,name+'.png'))
  }
  await save('body','body',{})
  if(animal==='squirrel')await save('tail','tail',{})
  await save('blink','head',{close:1})
  await save('drowsy','head',{close:.48})
  await save('right','head',{x:6,y:-1,curious:.55,wide:.042})
  await save('left','head',{x:-6,y:-1,curious:.55,wide:.042})
  await save('kind','head',{care:.4,wide:.08,smile:.6})
  for(let i=0;i<8;i++) await save('mouth'+i,'head',{open:i*.134,smile:.17})
  const tasks=['think','read','count','build','write']
  for(let i=0;i<12;i++){
    for(let j=0;j<tasks.length;j++) await save(tasks[j]+i,'full',{isFull:true,job:j+2,t:.29+i*[.28,.35,.27,.25,.355][j],mood:[1,0,5,3,0][j]})
    await save('joy'+i,'full',{isFull:true,job:0,mood:2,t:i*.11+.08,jump:true})
  }
  if(animal==='bird'){
    const dir=path.join(root,'Watch/Assets.xcassets/AppIcon.appiconset')
    fs.mkdirSync(dir,{recursive:true})
    const info={version:1,author:'xcode'}
    fs.writeFileSync(path.join(dir,'../Contents.json'),JSON.stringify({info},null,2))
    fs.writeFileSync(path.join(dir,'Contents.json'),JSON.stringify({images:[{filename:'Lumi.png',idiom:'universal',platform:'watchos',size:'1024x1024'}],info},null,2))
    put(await frame.evaluate(()=>makeIcon()),path.join(dir,'Lumi.png'))
  }
  await page.close()
}
;(async()=>{
 const browser=await chromium.launch({executablePath})
 try {
   await render(browser,'bird','Lumi-Gesten.html')
   await render(browser,'squirrel','Lumi-Eichhoernchen.html')
 }finally{await browser.close()}
})().catch(err=>{console.error(String(err.stack).slice(0,600));process.exitCode=1})
