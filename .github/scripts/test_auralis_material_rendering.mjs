import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import test from "node:test";
import vm from "node:vm";

const qml = new URL("../../qt-ui/qml/", import.meta.url);
const progress = readFileSync(new URL("ProgressMotion.qml", qml), "utf8");
const graph = readFileSync(new URL("TransferGraph.qml", qml), "utf8");
function method(source, name) {
  const match = source.match(new RegExp("    function " + name + "\\(([^)]*)\\) \\{([\\s\\S]*?)\\n    \\}"));
  assert.ok(match, name);
  return `function ${name}(${match[1]}) {${match[2]}}`;
}
function canvas() {
  const calls = [], strokes = [];
  let path = [];
  const ctx = { calls, strokes };
  for (const name of ["reset", "clearRect", "lineTo", "moveTo", "quadraticCurveTo", "closePath",
    "fill", "stroke", "save", "restore", "clip", "fillRect", "rect", "arc", "translate"]) {
    ctx[name] = (...args) => {
      for (const value of args) assert.ok(Number.isFinite(value), `${name}: ${value}`);
      calls.push([name, ...args]);
      if (name === "moveTo" || name === "lineTo") path.push(args);
      if (name === "stroke") strokes.push(path.map(point => [...point]));
    };
  }
  // A curve segment ends on its sample; its control points are kept to check for overshoot.
  ctx.bezierCurveTo = (...args) => {
    assert.ok(args.every(Number.isFinite), `bezierCurveTo: ${args}`);
    calls.push(["bezierCurveTo", ...args]);
    path.push(args.slice(4));
  };
  ctx.beginPath = () => { path = []; };
  ctx.createLinearGradient = (...args) => {
    assert.ok(args.every(Number.isFinite));
    return { addColorStop(offset) { assert.ok(offset >= 0 && offset <= 1); } };
  };
  ctx.createRadialGradient = (...args) => {
    assert.ok(args.every(Number.isFinite) && args[2] >= 0 && args[5] >= 0);
    return { addColorStop(offset) { assert.ok(offset >= 0 && offset <= 1); } };
  };
  return ctx;
}
const graphMaterials = ["jelly", "frosted", "crystal", "satin", "pearl", "aurora-mesh", "carbon", "mercury",
  "neon", "northern-lights", "liquid", "candy"];
const tone = { edge: "white", core: "teal", body: "purple", glow: "violet", hsvHue: .7 };
function graphContext(ctx, samples, extra) {
  return { ctx, samples, width: 201, height: 100, headRoom: 0, classicTrace: false, flowEnabled: false, flowPhase: 0,
    light: false, optic: 0, animationStyle: "classic", lighting: { reflection: 1, halo: 1, haloWidth: 1, depth: 1, caustic: 0 },
    opticalShade: () => "shade", lineColor: "purple", endpointColor: "teal", frostStart: "white", frostEnd: "cyan",
    lineTone: tone, endpointTone: tone, Qt: { hsva: () => "hue" },
    MaterialTheme: { rgba: color => color, mix: color => color }, ...extra };
}
const graphPainters = ["trace", "curve", "tangents", "heights", "gradient", "band", "spectrum", "bubbles", "currents",
  "skinBody", "skinInterior", "skinEdge", "head", "paintJelly", "paintSatin", "paintWave", "paintBeads"]

test("each graph material preserves sample values and its top-edge coordinates", () => {
  const helpers = graphPainters.map(name => method(graph, name)).join("\n");
  for (const graphMaterial of graphMaterials) for (const compact of [false, true]) for (const graphShape of ["area", "line"]) {
    const samples = [0, 2, 7, 3, 9, 1], original = [...samples], ctx = canvas();
    const draw = graphMaterial === "satin" && graphShape === "line" ? "paintSatin(ctx,10,99,90)" : "paintJelly(ctx,10,99,90,null)";
    vm.runInNewContext(helpers + ";" + draw, graphContext(ctx, samples, { compact, graphMaterial, graphShape }));
    const expected = samples.map((value, index) => [index * 40, 99 - value / 10 * 90]);
    assert.deepEqual(ctx.strokes.at(-1), expected);
    assert.deepEqual(samples, original);
  }
});

test("smooth graph curves pass through every sample without overshooting it", () => {
  const helpers = graphPainters.map(name => method(graph, name)).join("\n");
  for (const samples of [[0, 2, 7, 3, 9, 1], [5, 5, 5, 0, 10, 10, 1], [0, 0, 12, 0, 0], [1, 2, 3, 4, 5, 60]]) {
    const ctx = canvas(), ys = samples.map(value => 99 - value / 60 * 90);
    vm.runInNewContext(helpers + ";ctx.beginPath();curve(ctx,ys,40)", graphContext(ctx, samples, { ys, graphMaterial: "jelly" }));
    const segments = ctx.calls.filter(([name]) => name === "bezierCurveTo");
    assert.equal(segments.length, samples.length - 1);
    segments.forEach(([, x1, y1, x2, y2, x, y], index) => {
      const low = Math.min(ys[index], ys[index + 1]) - 1e-9, high = Math.max(ys[index], ys[index + 1]) + 1e-9;
      assert.deepEqual([x, y], [(index + 1) * 40, ys[index + 1]]);
      assert.ok(y1 >= low && y1 <= high && y2 >= low && y2 <= high, `segment ${index} overshoots`);
      assert.ok(x1 > index * 40 && x1 < x2 && x2 < x);
    });
  }
});

test("mirror wave and bead graphs keep each sample's measured size", () => {
  const helpers = graphPainters.map(name => method(graph, name)).join("\n");
  for (const graphMaterial of ["default", ...graphMaterials]) for (const compact of [false, true]) {
    const samples = [0, 2, 7, 3, 9, 1], ctx = canvas();
    vm.runInNewContext(helpers + ";paintWave(ctx,10,null)", graphContext(ctx, samples, { compact, graphMaterial, graphShape: "wave" }));
    const half = 50 - (compact ? 2 : 5);
    const upper = samples.map((value, index) => [index * 40, 50 - value / 10 * half]);
    const lower = samples.map((value, index) => [index * 40, 50 + value / 10 * half]);
    const same = (path, points) => JSON.stringify(path) === JSON.stringify(points);
    assert.ok(ctx.strokes.some(path => same(path, upper)), "upper edge");
    assert.deepEqual(ctx.strokes.at(-1), lower);
  }
  for (const compact of [false, true]) {
    const samples = [0, 2, 7, 3, 9, 1], ctx = canvas();
    vm.runInNewContext(helpers + ";paintBeads(ctx,10,99,90)", graphContext(ctx, samples, { compact, graphMaterial: "default" }));
    const stride = 201 / samples.length, diameter = Math.max(2, Math.min(stride * .82, compact ? 4.5 : 10));
    const pitch = diameter + Math.max(.8, diameter * .16);
    for (let i = 0; i < samples.length; ++i) {
      const beads = ctx.calls.filter(([name, x, , radius]) => name === "arc" && x === i * stride + stride / 2 && radius === diameter / 2);
      const whole = Math.floor(samples[i] / 10 * 90 / pitch);
      assert.ok(beads.length >= whole, `column ${i}`);
    }
    assert.deepEqual(samples, [0, 2, 7, 3, 9, 1]);
  }
});

test("bar materials preserve the measured height of every sample", () => {
  const code=["gradient","roundedBar","pinpointReflection","drawBars"].map(name=>method(graph,name)).join("\n")+";drawBars(ctx,10,99,90,'glow','core','edge',null);";
  for (const graphMaterial of ["default",...graphMaterials]) {
    const samples=[0,2,7,3,9,1], ctx=canvas(), tone={edge:"white",core:"teal",body:"purple"};
    vm.runInNewContext(code,{ctx,samples,width:201,height:100,compact:false,light:false,graphMaterial,optic:0,
      lineColor:"teal",endpointColor:"purple",lineTone:tone,endpointTone:tone,
      lighting:{halo:1,haloWidth:1,reflection:1,depth:1,caustic:0},MaterialTheme:{rgba:color=>color,mix:color=>color}});
    for(let i=1;i<samples.length;i++) {
      const x=i*33.5+1.5,h=samples[i]/10*90;
      assert.ok(ctx.calls.some(([name,px,py,pw,ph])=>name === "fillRect" && px === x && py === 99-h && pw === 30.5 && ph === h));
    }
    assert.deepEqual(samples,[0,2,7,3,9,1]);
  }
});

function library(name, imports = {}) {
  const context = {...imports};
  vm.runInNewContext(readFileSync(new URL(name, qml), "utf8").replace(/^\.(?:pragma|import).*$/gm, ""), context);
  return context;
}
const styles = library("ProgressStyles.js");
const geometry = library("MaterialGeometry.js");
const artwork = library("ProgressArtwork.js", {Styles:styles, Geometry:geometry});

test("each layout has three own motions and a static option; old settings migrate safely", () => {
  const seen = new Set();
  for (const {value:layout} of styles.layouts()) {
    const choices=styles.choices(layout);
    assert.equal(choices.length,4);
    assert.equal(choices.at(-1).value,"none");
    for (const choice of choices.slice(0,-1)) { assert.ok(!seen.has(choice.value)); seen.add(choice.value); }
    for (const legacy of [undefined,"bogus","classic","water","jelly","sheen","heartbeat","tide","elastic","glints","current"])
      assert.ok(choices.some(option=>option.value===styles.normalize(layout,legacy)));
    assert.equal(styles.normalize(layout,"none"),"none");
  }
  assert.equal(styles.layouts().length,15);
  assert.equal(seen.size,45);
  assert.equal(styles.layout("liquid-capsule"),"classic");
  assert.deepEqual(JSON.parse(JSON.stringify(styles.remembered({"elastic-gel":"gel-spring",invalid:"bad"}))),{"elastic-gel":"gel-spring"});
});

test("new artwork stays clipped to progress at normal, compact, tiny and empty sizes", () => {
  for(const {value:layout} of styles.layouts().filter(option=>styles.artistic(option.value))) {
    for(const {value:animation} of styles.choices(layout)) for(const width of [0,2,320]) for(const height of [3,14,32]) for(const amount of [0,.01,.42,1]) {
      const ctx=canvas();
      ctx.bezierCurveTo=(...args)=>assert.ok(args.every(Number.isFinite));
      artwork.draw(ctx,{width,height,amount,layout,animation,phase:1.25,shape:"round",startColor:"#9069f8",endColor:"#ba98ff",finish:{reflection:.7,depth:.4,optic:6}});
      if(!width||!amount) assert.equal(ctx.calls.length,0);
      else {
        assert.ok(ctx.calls.filter(([name])=>name==="clip").length>=2);
        assert.ok(ctx.calls.some(([name,x,y,w,h])=>name==="rect"&&x===0&&y===0&&w===width*amount&&h===height));
        assert.equal(ctx.globalCompositeOperation,"source-atop");
      }
    }
  }
});

test("legacy overlay uses the exact masked front rather than painting an unfilled track", () => {
  const code=method(progress,"drawProgress")+";drawProgress(ctx);";
  for(const layoutStyle of ["status-track","pill-segments","thin-line"]) for(const {value:animationStyle} of styles.choices(layoutStyle)) {
    for(const fraction of [0,.42,1]) for(const fillMask of ["","M 0 0 H 125 V 24 H 0 Z"]) {
      const ctx=canvas();
      vm.runInNewContext(code,{ctx,width:300,height:24,fraction,clipFront:125,layoutStyle,animationStyle,fillMask,phase:1.25,startColor:"#9069f8",endColor:"#ba98ff",Styles:styles,Artwork:artwork});
      assert.equal(ctx.calls[0][0],"reset");assert.equal(ctx.calls[1][0],"clearRect");
      if(!fraction||!fillMask||animationStyle==="none") assert.equal(ctx.calls.length,2);
      else assert.ok(ctx.calls.some(([name,x,y,w])=>name==="rect"&&w===125));
    }
  }
});
