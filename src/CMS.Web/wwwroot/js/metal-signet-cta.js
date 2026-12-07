/* ==========================================================================
   MetalSignetCta — Vanilla ES Module Port for AcademixOne CMS
   Extruded, bevelled 3D metal brand mark powered by Three.js (lazy-loaded).
   ========================================================================== */

const DEFAULT_SYMBOL = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 200 200">
  <path fill="#1e1b7a" d="M100 18 L166 48 L100 78 L34 48 Z"/>
  <path fill="#1e1b7a" d="M60 66 L100 84 L140 66 L140 94 C124 102 76 102 60 94 Z"/>
  <path fill="#06d6d0" data-z="0.06" d="M102 43 L150 65 L150 86 L142 86 L142 70 L99 50 Z"/>
  <path fill="#06d6d0" data-z="0.06" d="M146 86 C150 86 153 89 153 93 C153 96 151 98 149 99 L155 116 L137 116 L143 99 C141 98 139 96 139 93 C139 89 142 86 146 86 Z"/>
  <path fill="#ffffff" d="M24 102 C44 94 68 95 85 103 L85 166 C67 160 44 160 24 166 Z"/>
  <path fill="#ffffff" d="M115 103 C132 95 156 94 176 102 L176 166 C156 160 133 160 115 166 Z"/>
  <path fill="#e2e8f0" d="M24 169 C55 163 82 168 100 177 C118 168 145 163 176 169 L176 177 C145 171 118 176 100 185 C82 176 55 171 24 177 Z"/>
  <path fill="#0284e8" data-z="0.07" d="M85 96 L109 96 L109 175 L91 175 L91 113 L77 113 Z"/>
</svg>`;

const REST_TILT = -0.16;
const REST_TURN = -0.55;
const IDLE_SPEED = 0.26;
const DRAG_GAIN = 0.01;
const MAX_TILT = 1.1;

const FLAT_COLOR = {
  polished: '#a9aaac',
  black: '#303033',
  anodized: ''
};

export function mountMetalSignetCta(root, options = {}) {
  if (!root) return;

  const symbol = options.symbol || DEFAULT_SYMBOL;
  const baseFinish = options.finish || 'polished';
  const color = options.color || '#3b82f6';
  const depth = Math.max(0.02, Math.min(0.2, options.depth ?? 0.075));
  const tone = options.tone || 'dark';
  const reduce = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches;

  const card = root.querySelector('.msc-card');
  const kickerEl = root.querySelector('.msc-kicker');
  const accentEl = root.querySelector('.msc-accent');
  const bodyEl = root.querySelector('.msc-body');
  const primaryEl = root.querySelector('.msc-primary');
  const factsEl = root.querySelector('.msc-facts');
  const switchWrap = root.querySelector('.msc-switch');
  const hintEl = root.querySelector('.msc-hint');
  const box = root.querySelector('.msc-box');
  const flat = root.querySelector('.msc-flat');
  const stage = root.querySelector('.msc-stage');
  const grainEl = root.querySelector('.msc-grain');
  const glowEl = root.querySelector('.msc-glow');

  if (!card || !box || !flat || !stage) return;

  flat.innerHTML = symbol;
  let currentFinish = baseFinish;
  let sceneCtrl = null;

  function applyLook(look) {
    currentFinish = look;
    const pageLight = document.documentElement.getAttribute('data-theme') === 'light';
    const isDark = look === 'black' ? false : !pageLight;
    const ink = isDark ? '#f4f4f2' : '#0f172a';

    card.style.background = 'var(--cosmic-surface)';
    card.style.backdropFilter = 'blur(14px)';
    card.style.webkitBackdropFilter = 'blur(14px)';
    card.style.borderColor = 'var(--cosmic-border-strong)';
    card.style.color = ink;

    if (grainEl) {
      grainEl.style.opacity = '0';
    }
    if (glowEl) {
      glowEl.style.background = isDark
        ? 'radial-gradient(55% 70% at 78% 40%, rgba(59,130,246,0.10), transparent 70%)'
        : 'radial-gradient(55% 70% at 78% 40%, rgba(255,255,255,0.45), transparent 70%)';
    }
    if (kickerEl) kickerEl.style.color = isDark ? 'rgba(244,244,242,0.58)' : 'rgba(15,23,42,0.6)';
    if (accentEl) accentEl.style.color = isDark ? '#60a5fa' : '#2563eb';
    if (bodyEl) bodyEl.style.color = isDark ? 'rgba(244,244,242,0.7)' : 'rgba(15,23,42,0.68)';
    if (primaryEl) {
      primaryEl.style.backgroundColor = isDark ? '#f4f4f2' : '#0f172a';
      primaryEl.style.color = isDark ? '#0f172a' : '#ffffff';
    }
    if (factsEl) factsEl.style.color = isDark ? 'rgba(244,244,242,0.5)' : 'rgba(15,23,42,0.56)';
    if (switchWrap) switchWrap.style.backgroundColor = isDark ? 'rgba(255,255,255,0.07)' : 'rgba(37,99,235,0.08)';
    if (hintEl) hintEl.style.color = isDark ? 'rgba(244,244,242,0.45)' : 'rgba(15,23,42,0.48)';
    flat.style.color = FLAT_COLOR[look] || color;

    root.querySelectorAll('.msc-look').forEach((btn) => {
      const on = btn.dataset.finish === look;
      btn.setAttribute('aria-checked', on ? 'true' : 'false');
      btn.classList.toggle('is-on', on);
      btn.style.color = on ? ink : isDark ? 'rgba(244,244,242,0.55)' : 'rgba(15,23,42,0.55)';
      const pill = btn.querySelector('.msc-look-pill');
      if (pill) {
        pill.style.backgroundColor = isDark ? 'rgba(255,255,255,0.12)' : 'rgba(255,255,255,0.88)';
        pill.style.opacity = on ? '1' : '0';
      }
    });

    sceneCtrl?.setFinish(look);
  }

  const pageThemeObs = new MutationObserver(() => applyLook(currentFinish));
  pageThemeObs.observe(document.documentElement, { attributes: true, attributeFilter: ['data-theme'] });

  root.querySelectorAll('.msc-look').forEach((btn) => {
    btn.addEventListener('click', () => applyLook(btn.dataset.finish));
  });

  applyLook(baseFinish);

  // Reveal animations
  const revealEls = root.querySelectorAll('.msc-reveal');
  if (!reduce && 'IntersectionObserver' in window) {
    const revObs = new IntersectionObserver((entries) => {
      if (entries.some((e) => e.isIntersecting)) {
        revealEls.forEach((el) => el.classList.add('is-shown'));
        revObs.disconnect();
      }
    }, { threshold: 0.2 });
    revObs.observe(card);
  } else {
    revealEls.forEach((el) => el.classList.add('is-shown'));
  }

  // Lazy-load Three.js when near viewport
  function hasWebGL() {
    try {
      const probe = document.createElement('canvas');
      const gl = probe.getContext('webgl2') || probe.getContext('webgl');
      if (!gl) return false;
      gl.getExtension('WEBGL_lose_context')?.loseContext();
      return true;
    } catch {
      return false;
    }
  }

  let started = false;
  async function startThree() {
    if (started || !hasWebGL()) return;
    started = true;
    try {
      const [THREE, { SVGLoader }, { toCreasedNormals }] = await Promise.all([
        import('https://esm.sh/three@0.170.0'),
        import('https://esm.sh/three@0.170.0/examples/jsm/loaders/SVGLoader.js'),
        import('https://esm.sh/three@0.170.0/examples/jsm/utils/BufferGeometryUtils.js')
      ]);
      sceneCtrl = buildScene(THREE, SVGLoader, toCreasedNormals, box, stage, {
        symbol,
        finish: currentFinish,
        color,
        depth,
        reduce,
        onReady: () => {
          flat.style.opacity = '0';
          stage.style.opacity = '1';
        }
      });
    } catch (err) {
      console.warn('MetalSignetCta Three.js fallback:', err);
    }
  }

  if ('IntersectionObserver' in window) {
    const near = new IntersectionObserver((entries) => {
      if (!entries.some((e) => e.isIntersecting)) return;
      near.disconnect();
      void startThree();
    }, { rootMargin: '400px 0px' });
    near.observe(box);
  } else {
    void startThree();
  }
}

function buildScene(THREE, SVGLoader, toCreasedNormals, box, stage, opts) {
  const parsed = new SVGLoader().parse(opts.symbol);
  const filled = parsed.paths.filter((p) => p.userData?.style?.fill !== 'none');
  const activePaths = filled.length ? filled : parsed.paths;
  const shapeEntries = activePaths.flatMap((p) => {
    const fillHex = p.userData?.style?.fill || '#3b82f6';
    const zOffset = parseFloat(p.userData?.node?.getAttribute?.('data-z') || '0');
    return SVGLoader.createShapes(p).map((shape) => ({ shape, fillHex, zOffset }));
  });
  const shapes = shapeEntries.map((e) => e.shape);
  if (!shapes.length) throw new Error('no filled shapes in symbol');

  const renderer = new THREE.WebGLRenderer({ alpha: true, antialias: true });
  renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, 2));
  renderer.setClearColor(0x000000, 0);
  renderer.toneMapping = THREE.NeutralToneMapping;
  const canvas = renderer.domElement;
  canvas.style.width = '100%';
  canvas.style.height = '100%';
  canvas.style.display = 'block';
  canvas.style.touchAction = 'pan-y';
  stage.append(canvas);

  const disposables = [];
  const keep = (item) => { disposables.push(item); return item; };

  const scene = new THREE.Scene();
  const camera = new THREE.PerspectiveCamera(34, 1, 0.1, 100);
  camera.position.set(0, 0, 6.3);

  const env = keep(makeStudio(THREE, renderer));
  scene.environment = env.texture;

  const lights = new THREE.Group();
  scene.add(lights);
  const addLight = (c, intensity, x, y, z) => {
    const l = new THREE.DirectionalLight(c, intensity);
    l.position.set(x, y, z);
    lights.add(l);
  };
  addLight(0xfffaf5, 2.4, -3.5, 4.5, 3);
  addLight(0xe6efff, 1.65, 4, 1.2, -1.8);
  addLight(0xffffff, 0.62, -1, -3, 2);
  addLight(0xffffff, 0.9, -3, 2, -3);

  let seed = 9821;
  const rnd = () => {
    seed = (Math.imul(seed, 1664525) + 1013904223) | 0;
    return (seed >>> 0) / 4294967296;
  };
  const anisotropy = Math.min(8, renderer.capabilities.getMaxAnisotropy());
  const toTexture = (c, srgb = false) => {
    const t = keep(new THREE.CanvasTexture(c));
    t.wrapS = t.wrapT = THREE.RepeatWrapping;
    t.anisotropy = anisotropy;
    if (srgb) t.colorSpace = THREE.SRGBColorSpace;
    return t;
  };

  const streakMap = (size, fn) => {
    const c = document.createElement('canvas');
    c.width = c.height = size;
    const ctx = c.getContext('2d');
    const img = ctx.createImageData(size, size);
    for (let y = 0; y < size; y++) {
      const row = rnd() - 0.5;
      let streak = row;
      for (let x = 0; x < size; x++) {
        streak = 0.987 * streak + 0.013 * (rnd() - 0.5);
        const v = Math.max(0, Math.min(255, fn(row, streak, rnd() - 0.5)));
        const i = (y * size + x) * 4;
        img.data[i] = img.data[i + 1] = img.data[i + 2] = v;
        img.data[i + 3] = 255;
      }
    }
    ctx.putImageData(img, 0, 0);
    return toTexture(c);
  };

  const beadMaps = (size) => {
    const k = size / 1024;
    const c = document.createElement('canvas');
    c.width = c.height = size;
    const ctx = c.getContext('2d');
    const img = ctx.createImageData(size, size);
    for (let i = 0; i < img.data.length; i += 4) {
      const v = 128 + (rnd() - 0.5) * 42;
      img.data[i] = img.data[i + 1] = img.data[i + 2] = v;
      img.data[i + 3] = 255;
    }
    ctx.putImageData(img, 0, 0);
    const dots = Math.round(23500 * k * k);
    for (let i = 0; i < dots; i++) {
      const x = rnd() * size;
      const y = rnd() * size;
      const r = Math.max(0.5, (0.55 + Math.pow(rnd(), 1.7) * 2.15) * k);
      const v = Math.floor(30 + rnd() * 195);
      ctx.fillStyle = `rgba(${v},${v},${v},${0.28 + rnd() * 0.54})`;
      ctx.beginPath();
      ctx.ellipse(x, y, r, r * (0.68 + rnd() * 0.55), rnd() * Math.PI, 0, Math.PI * 2);
      ctx.fill();
    }
    const albedo = document.createElement('canvas');
    albedo.width = albedo.height = size;
    const actx = albedo.getContext('2d');
    const a = actx.createImageData(size, size);
    const h = ctx.getImageData(0, 0, size, size).data;
    for (let i = 0; i < a.data.length; i += 4) {
      const v = Math.max(153, Math.min(255, 219 + (h[i] - 128) * 0.65));
      a.data[i] = a.data[i + 1] = a.data[i + 2] = v;
      a.data[i + 3] = 255;
    }
    actx.putImageData(a, 0, 0);
    return { height: toTexture(c), albedo: toTexture(albedo, true) };
  };

  const physical = (p) => keep(new THREE.MeshPhysicalMaterial(p));
  const bead = beadMaps(512);
  const micro = streakMap(256, (r, s, n) => 128 + 2 * r + 2 * s + 14 * n);
  const rough = streakMap(256, (r, s, n) => 235 + 3 * r + 3 * s + 11 * n);
  const tint = new THREE.Color(opts.color);

  const finishes = {
    black: [
      physical({ color: 0x303236, map: bead.albedo, metalness: 0.38, roughness: 0.57, bumpMap: bead.height, bumpScale: 0.009, envMapIntensity: 1.05, specularIntensity: 0.78 }),
      physical({ color: 0x45484d, map: bead.albedo, metalness: 0.45, roughness: 0.48, bumpMap: bead.height, bumpScale: 0.008, envMapIntensity: 1.12, specularIntensity: 0.85 })
    ],
    anodized: [
      physical({ color: tint, metalness: 1, roughness: 0.3, roughnessMap: rough, bumpMap: micro, bumpScale: 0.0003, envMapIntensity: 1.15 }),
      physical({ color: tint.clone().lerp(new THREE.Color(0xffffff), 0.12), metalness: 1, roughness: 0.26, roughnessMap: rough, bumpMap: micro, bumpScale: 0.0003, envMapIntensity: 1.2 })
    ],
    polished: [
      physical({ color: 0xf2f3f4, metalness: 1, roughness: 0.115, roughnessMap: rough, bumpMap: micro, bumpScale: 0.0002, envMapIntensity: 1.06 }),
      physical({ color: 0xe9ebed, metalness: 1, roughness: 0.14, roughnessMap: rough, bumpMap: micro, bumpScale: 0.00022, envMapIntensity: 1.08 })
    ]
  };

  const bounds = new THREE.Box2();
  for (const shape of shapes) {
    for (const p of shape.getPoints(8)) bounds.expandByPoint(p);
  }
  const size = Math.max(bounds.max.x - bounds.min.x, bounds.max.y - bounds.min.y) || 1;
  const cx = (bounds.min.x + bounds.max.x) / 2;
  const cy = (bounds.min.y + bounds.max.y) / 2;
  const thickness = size * opts.depth;
  const bevel = size * 0.0045;
  const unit = 2.9 / size;

  const model = new THREE.Group();
  scene.add(model);
  const meshes = [];
  const matCache = new Map();
  const getColorMaterials = (hex) => {
    if (matCache.has(hex)) return matCache.get(hex);
    const c = new THREE.Color(hex);
    const isWhite = c.r > 0.85 && c.g > 0.85 && c.b > 0.85;
    const faceMat = physical({
      color: c,
      metalness: isWhite ? 0.12 : 0.35,
      roughness: isWhite ? 0.22 : 0.28,
      roughnessMap: rough,
      bumpMap: micro,
      bumpScale: 0.00025,
      envMapIntensity: 1.15
    });
    const sideMat = physical({
      color: c.clone().lerp(new THREE.Color(isWhite ? 0xcbd5e1 : 0xffffff), 0.14),
      metalness: isWhite ? 0.18 : 0.45,
      roughness: 0.25,
      roughnessMap: rough,
      bumpMap: micro,
      bumpScale: 0.00025,
      envMapIntensity: 1.2
    });
    const pair = [faceMat, sideMat];
    matCache.set(hex, pair);
    return pair;
  };

  for (const entry of shapeEntries) {
    const geo = keep(
      toCreasedNormals(
        new THREE.ExtrudeGeometry(entry.shape, {
          depth: thickness,
          bevelEnabled: true,
          bevelThickness: bevel,
          bevelSize: bevel * 0.88,
          bevelSegments: 10,
          curveSegments: 96,
          steps: 1
        }),
        Math.PI / 5
      )
    );
    geo.translate(-cx, -cy, -thickness / 2);
    const uv = geo.attributes.uv;
    for (let i = 0; i < uv.count; i++) uv.setXY(i, uv.getX(i) / size, uv.getY(i) / size);
    uv.needsUpdate = true;
    geo.scale(unit, unit, unit);
    geo.rotateX(Math.PI);
    const mesh = new THREE.Mesh(geo, getColorMaterials(entry.fillHex));
    if (entry.zOffset) mesh.position.z = entry.zOffset;
    meshes.push(mesh);
    model.add(mesh);
  }

  const idleSpeed = opts.reduce ? 0 : IDLE_SPEED;
  let tilt = REST_TILT;
  let turn = REST_TURN;
  let targetTilt = tilt;
  let targetTurn = turn;
  let speed = idleSpeed;
  let dragging = false;
  let dragSpeed = 0;
  let lastX = 0;
  let lastY = 0;
  let lastMoveAt = 0;
  model.rotation.set(tilt, turn, 0);

  let onScreen = true;
  let running = false;
  let last = 0;

  const settled = () =>
    !dragging && speed === 0 &&
    Math.abs(targetTilt - tilt) < 1e-4 &&
    Math.abs(targetTurn - turn) < 1e-4 &&
    Math.abs(REST_TILT - targetTilt) < 1e-4;

  const frame = (now) => {
    const dt = Math.min((now - last) / 1000, 0.05);
    last = now;
    if (!dragging) {
      speed += (idleSpeed - speed) * (1 - Math.exp(-dt * 1.8));
      if (Math.abs(speed - idleSpeed) < 1e-4) speed = idleSpeed;
      targetTurn += speed * dt;
      targetTilt += (REST_TILT - targetTilt) * (1 - Math.exp(-dt * 2.4));
    }
    const follow = 1 - Math.exp(-dt * 11);
    tilt += (targetTilt - tilt) * follow;
    turn += (targetTurn - turn) * follow;
    model.rotation.set(tilt, turn, 0);
    renderer.render(scene, camera);
    if (settled()) stop();
  };

  function run() {
    if (running || !onScreen || document.hidden) return;
    running = true;
    last = performance.now();
    renderer.setAnimationLoop(frame);
  }
  function stop() {
    if (!running) return;
    running = false;
    renderer.setAnimationLoop(null);
  }
  const renderOnce = () => renderer.render(scene, camera);

  const resize = () => {
    const w = box.clientWidth;
    const h = box.clientHeight;
    if (!w || !h) return;
    renderer.setSize(w, h, false);
    camera.aspect = w / h;
    camera.updateProjectionMatrix();
    renderOnce();
  };
  const sizeObserver = new ResizeObserver(resize);
  sizeObserver.observe(box);
  resize();

  const seen = new IntersectionObserver((entries) => {
    onScreen = entries.some((e) => e.isIntersecting);
    if (onScreen) run();
    else stop();
  });
  seen.observe(box);
  const onVisibility = () => (document.hidden ? stop() : run());
  document.addEventListener('visibilitychange', onVisibility);

  const onDown = (e) => {
    if (e.pointerType === 'mouse' && e.button !== 0) return;
    dragging = true;
    dragSpeed = 0;
    lastX = e.clientX;
    lastY = e.clientY;
    lastMoveAt = performance.now();
    try { canvas.setPointerCapture(e.pointerId); } catch {}
    run();
  };
  const onMove = (e) => {
    if (!dragging) return;
    const now = performance.now();
    const dx = (e.clientX - lastX) * DRAG_GAIN;
    const dy = (e.clientY - lastY) * DRAG_GAIN;
    targetTurn += dx;
    targetTilt = Math.max(-MAX_TILT, Math.min(MAX_TILT, targetTilt + dy));
    const dtMove = Math.max((now - lastMoveAt) / 1000, 1 / 240);
    dragSpeed = dragSpeed * 0.6 + (dx / dtMove) * 0.4;
    lastX = e.clientX;
    lastY = e.clientY;
    lastMoveAt = now;
  };
  const onUp = () => {
    if (!dragging) return;
    dragging = false;
    const idleFor = (performance.now() - lastMoveAt) / 1000;
    const throwSpeed = idleFor > 0.12 ? 0 : dragSpeed;
    speed = opts.reduce ? 0 : Math.max(-6, Math.min(6, throwSpeed));
    run();
  };
  canvas.addEventListener('pointerdown', onDown);
  canvas.addEventListener('pointermove', onMove);
  canvas.addEventListener('pointerup', onUp);
  canvas.addEventListener('pointercancel', onUp);
  canvas.addEventListener('lostpointercapture', onUp);

  const setFinish = () => {
    lights.visible = true;
    renderOnce();
  };
  setFinish(opts.finish);
  opts.onReady();
  run();

  return {
    setFinish,
    dispose: () => {
      stop();
      sizeObserver.disconnect();
      seen.disconnect();
      document.removeEventListener('visibilitychange', onVisibility);
      canvas.removeEventListener('pointerdown', onDown);
      canvas.removeEventListener('pointermove', onMove);
      canvas.removeEventListener('pointerup', onUp);
      canvas.removeEventListener('pointercancel', onUp);
      canvas.removeEventListener('lostpointercapture', onUp);
      for (const d of disposables) d.dispose();
      renderer.dispose();
      renderer.forceContextLoss();
      canvas.remove();
    }
  };
}

function makeStudio(THREE, renderer) {
  const width = 1024;
  const target = new THREE.WebGLRenderTarget(width, width / 2, {
    type: THREE.HalfFloatType,
    minFilter: THREE.LinearFilter,
    magFilter: THREE.LinearFilter,
    depthBuffer: false,
    stencilBuffer: false,
    generateMipmaps: false
  });
  target.texture.mapping = THREE.EquirectangularReflectionMapping;
  target.texture.colorSpace = THREE.LinearSRGBColorSpace;
  const shader = new THREE.ShaderMaterial({
    depthTest: false,
    depthWrite: false,
    toneMapped: false,
    vertexShader: `varying vec2 vUv;void main(){vUv=uv;gl_Position=vec4(position.xy,0.,1.);}`,
    fragmentShader: `varying vec2 vUv;
const float PI=3.141592653589793;
float softbox(vec3 d,vec3 n,vec2 halfSize,float roll,float feather){
  n=normalize(n);float facing=dot(d,n);if(facing<=0.)return 0.;
  vec3 u=normalize(cross(vec3(0.,1.,0.),n));vec3 v=cross(n,u);
  vec2 p=vec2(dot(d,u),dot(d,v))/facing;
  float c=cos(roll),s=sin(roll);p=mat2(c,-s,s,c)*p;
  vec2 q=abs(p)-(halfSize-vec2(feather));
  float dist=length(max(q,0.))+min(max(q.x,q.y),0.)-feather;
  float edge=1.-smoothstep(-feather*.6,feather*.8,dist);
  float falloff=1.-.25*dot(p/halfSize,p/halfSize);
  return edge*clamp(falloff,.55,1.);
}
void main(){
  float phi=(vUv.x-.5)*2.*PI;float lat=(vUv.y-.5)*PI;
  vec3 d=vec3(cos(phi)*cos(lat),sin(lat),sin(phi)*cos(lat));
  vec3 l=vec3(.055,.059,.066)+vec3(.10,.105,.112)*smoothstep(-.9,.8,d.y);
  l+=vec3(3.15,3.18,3.2)*softbox(d,vec3(-.65,.42,.84),vec2(.47,.64),-.22,.075);
  l+=vec3(2.9,2.94,3.0)*softbox(d,vec3(.72,.22,.67),vec2(.16,.62),.33,.034);
  l+=vec3(1.5,1.52,1.55)*softbox(d,vec3(.14,.98,.12),vec2(.82,.36),.18,.12);
  l+=vec3(.85,.88,.91)*softbox(d,vec3(-.96,-.22,-.18),vec2(.38,.50),.21,.14);
  l+=vec3(2.6,2.62,2.66)*softbox(d,vec3(.45,.29,-.9),vec2(.43,.61),-.24,.06);
  l+=vec3(1.6,1.63,1.65)*softbox(d,vec3(-.54,.16,-.85),vec2(.14,.65),.48,.04);
  l+=vec3(.37,.39,.42)*softbox(d,vec3(.2,-.86,.46),vec2(.82,.40),-.1,.19);
  gl_FragColor=vec4(l,1.);
}`
  });
  const room = new THREE.Scene();
  const quad = new THREE.Mesh(new THREE.PlaneGeometry(2, 2), shader);
  quad.frustumCulled = false;
  room.add(quad);
  const previous = renderer.getRenderTarget();
  renderer.setRenderTarget(target);
  renderer.render(room, new THREE.Camera());
  renderer.setRenderTarget(previous);
  const pmrem = new THREE.PMREMGenerator(renderer);
  const envMap = pmrem.fromEquirectangular(target.texture);
  pmrem.dispose();
  quad.geometry.dispose();
  shader.dispose();
  target.dispose();
  return envMap;
}
