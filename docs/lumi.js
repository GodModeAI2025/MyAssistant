"use strict";

const byId = id => document.getElementById(id);
const reduceMotion = matchMedia("(prefers-reduced-motion: reduce)");
const animalButtons = Array.from(document.querySelectorAll("[data-animal]"));
const exampleButtons = Array.from(document.querySelectorAll("[data-case]"));
const layers = ["body", "face", "tail"].map(byId);
const hero = byId("greet");
const jump = byId("jump");
let animal = "bird";
let frameRequest, blinkTimer, resetTimer, revision = 0, selection = 0;
const lengths = {think:90,read:97,write:100,build:109,joy:90,count:90};
const sheets = new Map();

async function sheet(action) {
  const url = media(action + "-sheet");
  if (!sheets.has(url)) {
    if (sheets.size >= 2) sheets.delete(sheets.keys().next().value);
    const image = new Image();
    image.src = url;
    sheets.set(url, image.decode().then(() => image).catch(error => {
      sheets.delete(url);
      throw error;
    }));
  }
  return sheets.get(url);
}

function ease(t) {
  const x = Math.min(1, Math.max(0, t));
  return x*x*x*(10+x*(6*x-15));
}

// Sample the original 30 Hz drawings by elapsed time. A second tap takes
// the visible frame as its starting point, even during an existing handoff.
function sequence(canvas, image, action, previous, sourceOpacity = 1) {
  const pen = canvas.getContext("2d");
  const source = document.createElement("canvas");
  const size = source.width = source.height = canvas.width;
  if (previous) {
    const saved = source.getContext("2d");
    saved.globalAlpha = sourceOpacity;
    saved.drawImage(previous, 0, 0, size, size);
  }
  const started = performance.now();
  const length = lengths[action];
  const tile = image.naturalWidth/10;
  return time => {
    const elapsed = Math.max(0, time - started);
    const index = Math.floor(elapsed * .03);
    if (index >= length) return false;
    const blend = ease(elapsed/290);
    pen.clearRect(0, 0, size, size);
    if (blend < 1 && previous) {
      pen.globalAlpha = 1 - blend;
      pen.drawImage(source, 0, 0);
    }
    pen.globalCompositeOperation = "lighter";
    pen.globalAlpha = blend;
    pen.drawImage(image, (index%10)*tile, Math.floor(index/10)*tile, tile, tile, 0, 0, size, size);
    pen.globalAlpha = 1;
    pen.globalCompositeOperation = "source-over";
    return true;
  };
}
const media = name => "media/" + animal + "/" + name + ".webp";
const cache = new Map();
const acts = {joy:"Jubel",build:"Bauen",think:"Denken",write:"Schreiben",read:"Lesen",count:"Rechnen"};
let bag = [], lastAct;
function chooseAct() {
  if (!bag.length) {
    bag = Object.keys(acts);
    for (let i=bag.length-1;i>1;i--) {
      const j = 1 + Math.floor(Math.random() * i);
      [bag[i],bag[j]] = [bag[j],bag[i]];
    }
    if (lastAct === bag[0]) [bag[0],bag[1]] = [bag[1],bag[0]];
  }
  lastAct = bag.shift();
  return lastAct;
}

function preload(url) {
  if (!cache.has(url)) {
    // The full motion sheets have their own bounded cache.
    if (cache.size >= 44) cache.delete(cache.keys().next().value);
    const img = new Image();
    img.src = url;
    cache.set(url, img.decode().then(() => img).catch(() => {
      cache.delete(url);
      throw new Error("Bild ist gerade nicht verfügbar.");
    }));
  }
  return cache.get(url);
}

function showClock() {
  byId("clock").textContent = new Date().toLocaleTimeString("de-DE", { hour:"2-digit", minute:"2-digit" });
}
function glance() {
  clearTimeout(blinkTimer);
  if (document.hidden || reduceMotion.matches || !jump.hidden) return;
  blinkTimer = setTimeout(() => {
    const faces = Math.random() < .72
      ? [["drowsy",65],["blink",85],["drowsy",65]]
      : [[Math.random() < .5 ? "left" : "right",700]];
    const tick = () => {
      if (!faces.length) {
        byId("face").src = media("kind");
        glance();
        return;
      }
      const [name, delay] = faces.shift();
      byId("face").src = media(name);
      blinkTimer = setTimeout(tick, delay);
    };
    tick();
  }, 2100 + Math.random() * 3200);
}
function idle() {
  revision++;
  byId("pose").textContent = "Lumi";
  cancelAnimationFrame(frameRequest);
  clearTimeout(resetTimer);
  jump.hidden = true;
  jump.style.opacity = "1";
  byId("tail").hidden = animal !== "squirrel";
  if (animal === "squirrel") byId("tail").src = media("tail");
  byId("body").hidden = byId("face").hidden = false;
  byId("body").src = media("body");
  byId("face").src = media("kind");
  for (const name of ["drowsy","blink","left","right"]) preload(media(name)).catch(() => {});
  glance();
}
async function greet() {
  const selected = ++selection;
  const action = chooseAct();
  const still = reduceMotion.matches;
  let image;
  try { image = await (still ? preload(media(action + (action === "joy" ? 5 : 10))) : sheet(action)); }
  catch { if (selected === selection) idle(); return; }
  if (selected !== selection || document.hidden) return;
  const version = ++revision;
  cancelAnimationFrame(frameRequest);
  clearTimeout(resetTimer);
  clearTimeout(blinkTimer);
  byId("pose").textContent = acts[action];
  // A tap can arrive while a book is already fading back to the idle
  // layers. Keep the *displayed* alpha and the layers below that drawing.
  const previous = jump.hidden ? null : jump;
  const fromRig = !byId("body").hidden;
  const paint = sequence(jump, image, action, previous, Number(jump.style.opacity || 1));
  jump.hidden = false;
  jump.style.opacity = "1";
  if (still) {
    for (const layer of layers) layer.hidden = true;
    const pen = jump.getContext("2d");
    pen.clearRect(0,0,352,352);
    pen.drawImage(image,0,0,352,352);
    resetTimer = setTimeout(idle, 1300);
    return;
  }
  const start = performance.now();
  function draw(time) {
    if (version !== revision) return;
    if (!paint(time)) { idle(); return; }
    const t = Math.max(0, time - start);
    const remaining = lengths[action]/.03 - t;
    const leaving = ease(1 - remaining/310);
    const showRig = (fromRig && t < 290) || remaining < 310;
    for (const layer of layers) layer.hidden = !showRig || (layer.id === "tail" && animal !== "squirrel");
    jump.style.opacity = String(1 - leaving);
    frameRequest = requestAnimationFrame(draw);
  }
  draw(start);
}
const examples = {
  travel: [
    ["Fährt dieser Zug nach London?", "Does this train go to London?", "read8", "liest", "Weiter auf Deutsch", "de", "en"],
    ["Muss ich umsteigen?", "Do I need to change trains?", "think7", "denkt nach", "Antwort übersetzen", "de", "en"],
    ["Yes, but you'll need to change at Reading.", "Ja, aber Sie müssen in Reading umsteigen.", "read8", "liest", "Spanisch ausprobieren", "en", "de"],
    ["Könnten wir bitte die Rechnung bekommen?", "¿Nos trae la cuenta, por favor?", "read8", "liest", "Noch einmal", "de", "es"]
  ],
  pack: [
    ["Pack Pass und Ladekabel ein.", "Aufgeschrieben. Pass und Ladekabel. Was fehlt noch?", "write8", "schreibt", "Adapter ergänzen"],
    ["Und den Adapter.", "Aufgeschrieben. Adapter.", "write8", "schreibt", "Pass abhaken"],
    ["Ich habe den Pass eingepackt.", "Abgehakt. Pass.", "write8", "schreibt", "Liste ansehen"],
    ["Was fehlt noch?", "Das fehlt noch. Ladekabel und Adapter", "read8", "liest", "Noch einmal"]
  ],
  math: [
    ["Was ist 15 Prozent von 80?", "Das ergibt 12.", "count8", "rechnet", "Weiterrechnen"],
    ["Und mal 3?", "Das ergibt 36.", "count8", "rechnet", "Durch vier teilen"],
    ["Und durch 4?", "Das ergibt 9.", "joy6", "jubelt", "Noch einmal"]
  ]
};
let demo = "travel", step = 0, scene = 0, actFrame;
const exampleMotion = byId("exampleMotion");
function stillExample(frame) {
  exampleMotion.hidden = true;
  byId("act").src = media(frame);
  byId("act").hidden = false;
}
async function animateExample(action, version, fallback) {
  try {
    const image = await sheet(action);
    if (scene !== version || reduceMotion.matches || document.hidden) return;
    const previous = exampleMotion.hidden ? byId("act") : exampleMotion;
    const paint = sequence(exampleMotion, image, action, previous);
    exampleMotion.hidden = false;
    byId("act").hidden = true;
    function advance(time) {
      if (scene !== version || reduceMotion.matches || document.hidden) return;
      if (paint(time)) actFrame = requestAnimationFrame(advance);
      else byId("act").alt = "Lumi ruht auf der Leitung";
    }
    actFrame = requestAnimationFrame(advance);
  } catch { if (version === scene) stillExample(fallback); }
}
function render(animate = true) {
  scene++;
  cancelAnimationFrame(actFrame);
  const [question, answer, frame, description, next, from = "de", to = "de"] = examples[demo][step];
  byId("question").lang = from;
  byId("question").textContent = question;
  byId("answer").lang = to;
  byId("answer").textContent = answer;
  byId("act").alt = "Lumi " + description;
  byId("next").querySelector("span").textContent = next;
  byId("next-symbol").setAttribute("href", step === examples[demo].length-1 ? "#replay" : "#arrow");
  if (animate && !reduceMotion.matches && byId("answer").animate) {
    animateExample(frame.replace(/\d+$/, ""), scene, frame);
    byId("answer").animate([{opacity:0,transform:"translateY(7px)"},{opacity:1,transform:"translateY(0)"}],
                           {duration:280,easing:"ease-out"});
  } else stillExample(frame);
}
hero.addEventListener("click",greet);
animalButtons.forEach(button => button.addEventListener("click", () => {
  if (button.dataset.animal === animal) { greet(); return; }
  selection++;
  animal = button.dataset.animal;
  animalButtons.forEach(b => b.setAttribute("aria-pressed", String(b===button)));
  bag = [];
  lastAct = undefined;
  hero.setAttribute("aria-label", animal === "bird" ? "Nächste Bewegung des Vogels zeigen" : "Nächste Bewegung des Eichhörnchens zeigen");
  idle();
  render(false);
}));
function selectDemo(name) {
  demo = name;
  step = 0;
  exampleButtons.forEach(b => b.setAttribute("aria-pressed", String(b.dataset.case===demo)));
  render();
}
exampleButtons.forEach(button => button.addEventListener("click", () => selectDemo(button.dataset.case)));
document.querySelectorAll("[data-preview]").forEach(link => link.addEventListener("click", () => {
  selectDemo(link.dataset.preview);
}));
byId("next").addEventListener("click", () => {
  step = (step + 1) % examples[demo].length;
  render();
});
function openDetail() {
  const target = byId(location.hash.slice(1));
  if (target?.tagName === "DETAILS") target.open = true;
}
document.querySelectorAll('a[href^="#"]').forEach(a => a.addEventListener("click", () => {
  const target = byId(a.hash.slice(1));
  if (target?.tagName === "DETAILS") target.open = true;
}));
window.addEventListener("hashchange",openDetail);
document.addEventListener("visibilitychange",() => { selection++; showClock(); idle(); render(false); });
reduceMotion.addEventListener("change",() => { selection++; idle(); render(false); });
showClock();
setInterval(showClock, 15000);
idle();
openDetail();
