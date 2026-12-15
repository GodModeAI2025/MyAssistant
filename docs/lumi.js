"use strict";

const byId = id => document.getElementById(id);
const reduceMotion = matchMedia("(prefers-reduced-motion: reduce)");
const animalButtons = Array.from(document.querySelectorAll("[data-animal]"));
const exampleButtons = Array.from(document.querySelectorAll("[data-case]"));
const layers = ["body", "face", "tail"].map(byId);
const hero = byId("greet");
const jump = byId("jump");
let animal = "bird";
let frameRequest, blinkTimer, resetTimer, revision = 0;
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
    // Keep at most three decoded actions plus the idle layers.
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
  byId("tail").hidden = animal !== "squirrel";
  if (animal === "squirrel") byId("tail").src = media("tail");
  byId("body").hidden = byId("face").hidden = false;
  byId("body").src = media("body");
  byId("face").src = media("kind");
  for (const name of ["drowsy","blink","left","right"]) preload(media(name)).catch(() => {});
  glance();
}
async function greet() {
  idle();
  const version = revision;
  const action = chooseAct();
  const frames = reduceMotion.matches ? [action === "joy" ? 5 : 10] : Array.from({length:12},(_,i) => i);
  let images;
  try { images = await Promise.all(frames.map(i => preload(media(action + i)))); }
  catch { if (version === revision) idle(); return; }
  if (version !== revision || document.hidden) return;
  clearTimeout(blinkTimer);
  byId("pose").textContent = acts[action];
  for (const layer of layers) layer.hidden = true;
  jump.src = images[0].src;
  jump.hidden = false;
  if (reduceMotion.matches) {
    resetTimer = setTimeout(idle, 1300);
    return;
  }
  const start = performance.now();
  function draw(time) {
    if (version !== revision) return;
    const frame = Math.max(0, Math.floor((time - start) / (action === "joy" ? 135 : 193)));
    if (frame >= images.length) { idle(); return; }
    if (jump.src !== images[frame].src) jump.src = images[frame].src;
    frameRequest = requestAnimationFrame(draw);
  }
  frameRequest = requestAnimationFrame(draw);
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
async function animateExample(action, version) {
  try {
    const frames = await Promise.all(Array.from({length:12}, (_,i) => preload(media(action+i))));
    const start = performance.now();
    function advance(time) {
      if (scene !== version || reduceMotion.matches || document.hidden) return;
      const i = Math.max(0, Math.floor((time - start) / 160));
      if (i >= frames.length) return;
      if (byId("act").src !== frames[i].src) byId("act").src = frames[i].src;
      actFrame = requestAnimationFrame(advance);
    }
    actFrame = requestAnimationFrame(advance);
  } catch { /* The original still remains visible if an extra frame fails to load. */ }
}
function render(animate = true) {
  scene++;
  cancelAnimationFrame(actFrame);
  const [question, answer, frame, description, next, from = "de", to = "de"] = examples[demo][step];
  byId("question").lang = from;
  byId("question").textContent = question;
  byId("answer").lang = to;
  byId("answer").textContent = answer;
  byId("act").src = media(frame);
  byId("act").alt = "Lumi " + description;
  byId("next").querySelector("span").textContent = next;
  byId("next-symbol").setAttribute("href", step === examples[demo].length-1 ? "#replay" : "#arrow");
  if (animate && !reduceMotion.matches && byId("answer").animate) {
    animateExample(frame.replace(/\d+$/, ""), scene);
    byId("answer").animate([{opacity:0,transform:"translateY(7px)"},{opacity:1,transform:"translateY(0)"}],
                           {duration:280,easing:"ease-out"});
  }
}
hero.addEventListener("click",greet);
animalButtons.forEach(button => button.addEventListener("click", () => {
  if (button.dataset.animal === animal) { greet(); return; }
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
document.addEventListener("visibilitychange",() => { showClock(); idle(); });
reduceMotion.addEventListener("change",idle);
showClock();
setInterval(showClock, 15000);
idle();
openDetail();
