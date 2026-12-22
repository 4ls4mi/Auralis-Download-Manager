// The popup as a slab of the app's HyperGlass over the page it opened on. The browser hands the
// extension a picture of the visible tab; it is drawn here, on this computer, and never stored or
// sent. Where the browser gives none (its own pages, the store), the popup keeps its theme's light.
(() => {
  const ext = globalThis.browser ?? globalThis.chrome;
  const root = document.documentElement;
  const glassy = globalThis.__auralisGlass;
  const { luminance } = globalThis.__auralisAppearanceProfile;
  const still = matchMedia("(prefers-reduced-motion: reduce)");
  // The browser allows two pictures a second.
  const EVERY = 700;

  glassy.glide(document.body, {
    items: "button:not(.undo), .switch, .choice, summary, select",
    hosts: ".tabs, dialog, .status, .panel-card, .send, .media, .piece",
    groups: [
      { host: ".tabs", chosen: '[aria-pressed="true"]' },
      { host: "#send", chosen: ".choice:has(input:checked)" },
    ],
  });

  // ---- the scroll bar: a slim glass thumb over the content, there while it is of use ----
  const thumb = document.createElement("i");
  thumb.className = "thumb";
  thumb.setAttribute("aria-hidden", "true");
  document.body.append(thumb);
  let resting;
  let drag = null;
  const room = () => root.scrollHeight - innerHeight;
  function bar(wake = true) {
    const need = room() > 1;
    thumb.hidden = !need;
    if (!need) return;
    const track = innerHeight - 12;
    const size = Math.max(32, track * innerHeight / root.scrollHeight);
    thumb.style.height = size + "px";
    thumb.style.transform = `translateY(${6 + (track - size) * scrollY / room()}px)`;
    if (!wake) return;
    thumb.classList.add("on");
    clearTimeout(resting);
    resting = setTimeout(() => { if (!drag) thumb.classList.remove("on"); }, 1100);
  }
  addEventListener("scroll", () => bar(), { passive: true });
  addEventListener("pointermove", (e) => {
    if (drag) scrollTo(0, drag.at + (e.clientY - drag.y) * room() / Math.max(1, innerHeight - 12 - thumb.offsetHeight));
    else if (e.clientX > innerWidth - 26) bar();
  });
  thumb.addEventListener("pointerdown", (e) => {
    e.preventDefault();
    thumb.setPointerCapture(e.pointerId);
    drag = { y: e.clientY, at: scrollY };
    thumb.classList.add("held");
  });
  for (const end of ["pointerup", "pointercancel"]) {
    thumb.addEventListener(end, () => {
      drag = null;
      thumb.classList.remove("held");
      bar();
    });
  }
  new ResizeObserver(() => bar()).observe(document.body);

  // ---- the slab ----
  const VERTEX = `#version 300 es
void main() { gl_Position = vec4(vec2(gl_VertexID == 1 ? 3.0 : -1.0, gl_VertexID == 2 ? 3.0 : -1.0), 0.0, 1.0); }`;
  // The app's own glass (qt-ui/shaders/hyperglass.frag), for one rounded slab.
  const FRAGMENT = `#version 300 es
precision highp float;
uniform sampler2D before, after;
uniform vec2 size, origin, page, texels, pointer;
uniform float density, blend, light, limit, glow;
uniform vec3 tint;
out vec4 result;
const float BAND = 18.0, FROST = 15.0;
float box(vec2 p, vec2 h, float r) { vec2 q = abs(p) - h + r; return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }
vec3 pick(vec2 point, float level) {
  vec2 uv = clamp((origin + point) / page, 0.001, 0.999);
  return mix(textureLod(before, uv, level).rgb, textureLod(after, uv, level).rgb, blend);
}
float levelFor(float radius) { return max(0.0, log2(max(radius * texels.x / page.x / 3.0, 1.0))); }
vec3 frosted(vec2 point, float radius) {
  float level = levelFor(radius);
  vec3 color = vec3(0.0);
  for (int tap = 0; tap < 28; ++tap) {
    float reach = sqrt((float(tap) + 0.5) / 28.0) * radius, angle = float(tap) * 2.39996323;
    color += pick(point + vec2(cos(angle), sin(angle)) * reach, level);
  }
  return color / 28.0;
}
vec3 readable(vec3 color) {
  vec3 linear = pow(max(color, 0.0), vec3(2.2));
  float luma = dot(linear, vec3(0.2126, 0.7152, 0.0722));
  if (light < 0.5) {
    float knee = limit * 0.55, room = limit - knee;
    if (luma > knee) linear *= (knee + room * (1.0 - exp(-(luma - knee) / room))) / max(luma, 1e-5);
  } else {
    float knee = min(1.0, limit + (1.0 - limit) * 0.45), room = max(knee - limit, 1e-5);
    if (luma < knee) linear = mix(linear, vec3(1.0), clamp((knee - room * (1.0 - exp(-(knee - luma) / room)) - luma) / max(1.0 - luma, 1e-5), 0.0, 1.0));
  }
  return pow(linear, vec3(1.0 / 2.2));
}
void main() {
  vec2 point = vec2(gl_FragCoord.x, size.y * density - gl_FragCoord.y) / density;
  vec2 halfSize = size * 0.5, centered = point - halfSize;
  float depth = max(-box(centered, halfSize, 8.0), 0.0);
  vec2 slope = vec2(box(centered + vec2(0.75, 0.0), halfSize, 8.0) - box(centered - vec2(0.75, 0.0), halfSize, 8.0),
                    box(centered + vec2(0.0, 0.75), halfSize, 8.0) - box(centered - vec2(0.0, 0.75), halfSize, 8.0));
  vec2 normal = length(slope) > 1e-5 ? normalize(slope) : vec2(0.0);
  vec3 color = frosted(point, FROST);
  float band = clamp(1.0 - depth / BAND, 0.0, 1.0);
  float mirror = smoothstep(0.0, 0.3, band);
  if (mirror > 0.001) {
    vec2 beyond = point + normal * depth * 2.2;
    vec3 reflected = frosted(beyond, 2.6);
    reflected.r = mix(reflected.r, pick(beyond + normal * 1.6, 0.5).r, 0.6);
    reflected.b = mix(reflected.b, pick(beyond - normal * 1.6, 0.5).b, 0.6);
    color = mix(color, reflected, mirror);
  }
  color = clamp(mix(vec3(dot(color, vec3(0.2126, 0.7152, 0.0722))), color, 1.4), 0.0, 1.0);
  color = readable(mix(color, tint, 0.34));
  float facing = dot(normal, normalize(vec2(-0.6, -0.8)));
  float lit = max(facing, 0.0), away = max(-facing, 0.0);
  float rim = exp(-depth / 1.15) * (0.16 + 0.62 * lit + 0.22 * away);
  float glint = exp(-pow((depth - 2.6) / 0.9, 2.0)) * 0.18 * lit;
  float shade = exp(-depth / 3.0) * away * 0.15;
  float follow = glow * 0.055 * exp(-dot(point - pointer, point - pointer) / 9000.0);
  result = vec4(clamp(color * (1.0 - shade) + rim + glint + band * band * 0.05 + follow, 0.0, 1.0), 1.0);
}`;

  const canvas = document.createElement("canvas");
  canvas.className = "slab";
  canvas.setAttribute("aria-hidden", "true");
  let gl = null, at = null, textures = [], picture = null, where = null;
  let blend = 1, started = 0, frame = 0, timer = 0, last = "", failures = 0, busy = false;
  const pointer = { x: 0, y: 0, glow: 0, aim: 0 };

  function start() {
    gl = canvas.getContext("webgl2", { alpha: false, antialias: false });
    if (!gl) return false;
    const program = gl.createProgram();
    for (const [type, source] of [[gl.VERTEX_SHADER, VERTEX], [gl.FRAGMENT_SHADER, FRAGMENT]]) {
      const shader = gl.createShader(type);
      gl.shaderSource(shader, source);
      gl.compileShader(shader);
      gl.attachShader(program, shader);
    }
    gl.linkProgram(program);
    if (!gl.getProgramParameter(program, gl.LINK_STATUS)) return (gl = null, false);
    gl.useProgram(program);
    at = new Proxy({}, { get: (known, name) => (known[name] ??= gl.getUniformLocation(program, name)) });
    textures = [gl.createTexture(), gl.createTexture()];
    document.body.prepend(canvas);
    return true;
  }
  const rgb = (name) => {
    const n = parseInt(getComputedStyle(root).getPropertyValue(name).trim().slice(1), 16) || 0;
    return [n >> 16 & 255, n >> 8 & 255, n & 255].map((v) => v / 255);
  };
  const hex = (name) => getComputedStyle(root).getPropertyValue(name).trim();
  function draw(now = performance.now()) {
    frame = 0;
    if (!gl || !picture || !where) return;
    blend = still.matches ? 1 : Math.min(1, (now - started) / 420);
    pointer.glow += (pointer.aim - pointer.glow) * .18;
    const density = Math.min(devicePixelRatio || 1, 2);
    const w = Math.round(innerWidth * density), h = Math.round(innerHeight * density);
    if (canvas.width !== w || canvas.height !== h) { canvas.width = w; canvas.height = h; }
    gl.viewport(0, 0, w, h);
    const isLight = root.dataset.appearance === "light";
    textures.forEach((texture, i) => { gl.activeTexture(gl.TEXTURE0 + i); gl.bindTexture(gl.TEXTURE_2D, texture); });
    gl.uniform1i(at.before, 0);
    gl.uniform1i(at.after, 1);
    gl.uniform2f(at.size, innerWidth, innerHeight);
    gl.uniform2f(at.origin, where.x, where.y);
    gl.uniform2f(at.page, where.width, where.height);
    gl.uniform2f(at.texels, picture.width, picture.height);
    gl.uniform2f(at.pointer, pointer.x, pointer.y);
    gl.uniform1f(at.glow, pointer.glow);
    gl.uniform1f(at.density, density);
    gl.uniform1f(at.blend, blend);
    gl.uniform1f(at.light, isLight ? 1 : 0);
    gl.uniform1f(at.limit, glassy.limitFor(luminance(hex("--muted")), isLight));
    gl.uniform3fv(at.tint, rgb("--bg"));
    gl.drawArrays(gl.TRIANGLES, 0, 3);
    if (blend < 1 || Math.abs(pointer.aim - pointer.glow) > .01) again();
  }
  const again = () => { if (!frame) frame = requestAnimationFrame(draw); };

  function fill(texture) {
    gl.activeTexture(gl.TEXTURE0);
    gl.bindTexture(gl.TEXTURE_2D, texture);
    gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, picture);
    gl.generateMipmap(gl.TEXTURE_2D);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR_MIPMAP_LINEAR);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE);
    gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE);
  }

  // Where the popup lies over the page, in the page's own points: the page fills the window's
  // lower part, inside its border.
  function spot(win, tab) {
    const spare = win.width - tab.width;
    const border = spare >= 0 && spare <= 32 ? spare / 2 : 8;
    return {
      x: screenX - (win.left + border), y: screenY - (win.top + win.height - Math.min(border, 8) - tab.height),
      width: tab.width, height: tab.height,
    };
  }

  function off() {
    delete root.dataset.live;
    picture = null;
    last = "";
  }
  async function look() {
    clearTimeout(timer);
    if (document.hidden || busy) return;
    // Classic themes, and "Browser" colors, have no such glass.
    if (root.dataset.glass !== "true") {
      off();
      return;
    }
    busy = true;
    try {
      const win = await ext.windows.getCurrent();
      const [tab] = await ext.tabs.query({ active: true, windowId: win.id });
      const data = await ext.tabs.captureVisibleTab(win.id, { format: "jpeg", quality: 55 });
      if (root.dataset.glass !== "true") return void off();
      where = spot(win, tab);
      failures = 0;
      if (data !== last) {
        const image = new Image();
        image.src = data;
        await image.decode();
        if (!gl && !start()) return void off();
        const small = document.createElement("canvas");
        const scale = Math.min(1, 1280 / image.naturalWidth);
        small.width = Math.max(1, Math.round(image.naturalWidth * scale));
        small.height = Math.max(1, Math.round(image.naturalHeight * scale));
        small.getContext("2d").drawImage(image, 0, 0, small.width, small.height);
        const first = !picture;
        picture = small;
        last = data;
        // The new picture eases in over the one before it.
        textures.reverse();
        fill(textures[1]);
        if (first) fill(textures[0]);
        started = first ? -1e4 : performance.now();
        root.dataset.live = "";
      }
      again();
    } catch {
      // No picture here (a page of the browser's own), or asked too soon.
      if ((failures += 1) > 2) return void off();
    } finally {
      busy = false;
    }
    timer = setTimeout(look, EVERY);
  }
  addEventListener("resize", again);
  addEventListener("pointermove", (e) => {
    pointer.x = e.clientX;
    pointer.y = e.clientY;
    pointer.aim = 1;
    if (picture) again();
  }, { passive: true });
  root.addEventListener("pointerleave", () => { pointer.aim = 0; if (picture) again(); });
  canvas.addEventListener("webglcontextlost", () => { gl = null; canvas.remove(); off(); });
  document.addEventListener("visibilitychange", look);
  new MutationObserver(() => { again(); if (!picture) look(); }).observe(root, { attributes: true, attributeFilter: ["data-glass", "data-appearance", "style"] });
  look();
})();
