import {
  Box3, BufferGeometry, CanvasTexture, Color, DirectionalLight, Group, HemisphereLight,
  LineBasicMaterial, LineLoop, Mesh, MeshBasicMaterial, OrthographicCamera,
  PlaneGeometry, Raycaster, Scene, Vector2, Vector3, WebGLRenderer,
} from 'three';
import { createOrbit } from './orbit';
import { loadSurface } from './surface';
import { BODY_MAP_CHANNEL } from '../messages';
import { PRIMARY_MUSCLE_COLOR, SECONDARY_MUSCLE_COLOR } from '../../../../utils/exerciseDetailMuscles';

const DETAIL_DELAY = 160;
const mount = document.getElementById('viewport');
const startedAt = performance.now();
let config = {
  primary: [], secondary: [], selected: [], primaryColor: PRIMARY_MUSCLE_COLOR, secondaryColor: SECONDARY_MUSCLE_COLOR,
  mode: 'visualization', rotation: true, zoom: true, paused: false, theme: 'dark',
};
let handle = null;
let disposed = false;

function emit(type, payload = {}) {
  const data = { channel: BODY_MAP_CHANNEL, type, ...payload };
  if (window.ReactNativeWebView) window.ReactNativeWebView.postMessage(JSON.stringify(data));
  else window.parent.postMessage(data, '*');
}

function configure(state) {
  config = { ...config, ...state };
  document.documentElement.dataset.theme = config.theme;
  handle?.configure();
}

function onMessage(event) {
  if (event.source !== window.parent || event.data?.channel !== BODY_MAP_CHANNEL) return;
  const { type, state, action } = event.data;
  if (type === 'state') configure(state);
  if (type === 'command') handle?.command(action);
  if (type === 'dispose') dispose();
}

function dispose() {
  if (disposed) return;
  disposed = true;
  handle?.dispose();
  window.removeEventListener('message', onMessage);
  window.removeEventListener('pagehide', onPageHide);
}

function onPageHide(event) {
  if (!event.persisted) dispose();
}

function fail() {
  if (disposed) return;
  emit('failure');
  dispose();
}

window.addEventListener('message', onMessage);
window.addEventListener('pagehide', onPageHide);
window.BodyMapViewer = {
  configure,
  command: (action) => handle?.command(action),
  dispose,
  metrics: () => handle?.metrics(),
};

function addStudioFloor(scene) {
  const floor = new Group();
  const shadowCanvas = Object.assign(document.createElement('canvas'), { width: 128, height: 128 });
  const canvas = shadowCanvas.getContext('2d');
  const glow = canvas.createRadialGradient(64, 64, 2, 64, 64, 62);
  glow.addColorStop(0, 'rgba(0,0,0,0.82)');
  glow.addColorStop(0.46, 'rgba(0,0,0,0.38)');
  glow.addColorStop(1, 'rgba(0,0,0,0)');
  canvas.fillStyle = glow;
  canvas.fillRect(0, 0, 128, 128);
  const shadowTexture = new CanvasTexture(shadowCanvas);
  const shadow = new Mesh(
    new PlaneGeometry(1.32, 1.13),
    new MeshBasicMaterial({ map: shadowTexture, transparent: true, depthWrite: false, opacity: 0.74 }),
  );
  shadow.rotation.x = -Math.PI / 2;
  shadow.position.y = -0.035;
  floor.add(shadow);

  const softLine = new LineBasicMaterial({ color: '#91a59a', transparent: true, opacity: 0.24 });
  for (const radius of [0.46, 0.69]) {
    const points = Array.from({ length: 96 }, (_, i) => {
      const angle = i * Math.PI / 48;
      return new Vector3(Math.sin(angle) * radius, -0.022, Math.cos(angle) * radius);
    });
    floor.add(new LineLoop(new BufferGeometry().setFromPoints(points), softLine));
  }
  scene.add(floor);
  return {
    theme(light) {
      softLine.color.set(light ? '#767e74' : '#89958c');
      softLine.opacity = light ? 0.33 : 0.27;
      shadow.material.opacity = light ? 0.34 : 0.75;
    },
    dispose() {
      for (const child of floor.children) child.geometry.dispose();
      shadowTexture.dispose();
      shadow.material.dispose();
      softLine.dispose();
    },
  };
}

async function start() {
  const renderer = new WebGLRenderer({ alpha: true, antialias: false, powerPreference: 'low-power' });
  const canvas = renderer.domElement;
  canvas.tabIndex = 0;
  canvas.setAttribute('aria-label', 'Mannequin 3D. Flèches pour pivoter, plus ou moins pour zoomer, 0 pour réinitialiser.');
  mount.append(canvas);
  const scene = new Scene();
  const camera = new OrthographicCamera(-1, 1, 1, -1, 0.1, 20);
  const raycaster = new Raycaster();
  const pointer = new Vector2();
  const center = new Vector3(0, 0.86, 0);
  const hemisphere = new HemisphereLight('#f1f5ff', '#827e78', 1.50);
  scene.add(hemisphere);
  for (const [color, strength, position] of [
    ['#fff6ec', 2.10, [-4, 5, 4]], ['#e7efff', 0.73, [3, 1, 2]], ['#edf4ff', 1.72, [1, 4, -4]],
  ]) {
    const light = new DirectionalLight(new Color(color), strength);
    light.position.set(...position);
    scene.add(light);
  }
  const floor = addStudioFloor(scene);
  let surface = null;
  let frame = 0;
  let width = 0;
  let height = 0;
  let pixelRatio = 0;
  let motionUntil = 0;
  let detailTimer = 0;
  let frames = 0;
  let loadMs = null;
  let firstFrameMs = null;
  let rasterWarning = false;
  const renderTimes = [];
  const frameTimes = [];

  function invalidate() {
    if (!frame && !config.paused && !disposed && !document.hidden) frame = requestAnimationFrame(render);
  }

  function invalidateCameraMovement() {
    motionUntil = performance.now() + DETAIL_DELAY;
    clearTimeout(detailTimer);
    detailTimer = setTimeout(invalidate, DETAIL_DELAY);
    invalidate();
  }

  function fit(moving) {
    const { clientWidth, clientHeight } = mount;
    const deviceRatio = window.devicePixelRatio || 1;
    // Keep the existing motion budget and resolve fine edges once the camera settles.
    const requestedRatio = moving ? Math.min(deviceRatio, 1.65) : Math.min(Math.max(deviceRatio, 1.25), 2.25);
    const ratioLimit = Math.min(requestedRatio, 1440 / Math.max(1, clientWidth), 1100 / Math.max(1, clientHeight));
    if (clientWidth !== width || clientHeight !== height || ratioLimit !== pixelRatio) {
      width = clientWidth;
      height = clientHeight;
      pixelRatio = ratioLimit;
      renderer.setDrawingBufferSize(width, height, pixelRatio);
    }
    const ratio = Math.max(0.01, width / Math.max(1, height));
    const vertical = Math.max(1.055, 0.57 / ratio) / orbit.view.zoom;
    camera.left = -vertical * ratio;
    camera.right = vertical * ratio;
    camera.bottom = -vertical;
    camera.top = vertical;
    camera.updateProjectionMatrix();
  }

  function refreshCamera(moving = false) {
    fit(moving);
    const { azimuth, pitch } = orbit.view;
    const horizontal = 4 * Math.cos(pitch);
    camera.position.set(center.x + horizontal * Math.sin(azimuth), center.y + 4 * Math.sin(pitch), center.z + horizontal * Math.cos(azimuth));
    camera.lookAt(center);
    camera.updateMatrixWorld();
  }

  function render(time) {
    frame = 0;
    if (config.paused || disposed || document.hidden || !surface) return;
    const keepMoving = orbit.settle(time);
    refreshCamera(keepMoving || performance.now() < motionUntil);
    const before = performance.now();
    renderer.render(scene, camera);
    if (rasterWarning) {
      fail();
      return;
    }
    if (renderTimes.length >= 360) {
      renderTimes.shift();
      frameTimes.shift();
    }
    renderTimes.push(performance.now() - before);
    frameTimes.push(time);
    frames++;
    if (firstFrameMs === null) {
      firstFrameMs = performance.now() - startedAt;
      emit('ready');
    }
    if (keepMoving) invalidate();
  }

  const orbit = createOrbit(canvas, {
    invalidate: invalidateCameraMovement,
    onTap(x, y) {
      if (!surface || config.mode !== 'selection') return;
      const bounds = canvas.getBoundingClientRect();
      if (x < bounds.left || x > bounds.right || y < bounds.top || y > bounds.bottom) return;
      pointer.set(2 * (x - bounds.left) / bounds.width - 1, 1 - 2 * (y - bounds.top) / bounds.height);
      refreshCamera();
      raycaster.setFromCamera(pointer, camera);
      const hit = raycaster.intersectObjects(surface.meshes, false)[0];
      const id = surface.pick(hit);
      if (id) emit('musclePress', { id });
    },
  });
  if (__BODY_MAP_REVIEW__) {
    // The capture-only bundle uses an identical frame for both assets.
    window.BodyMapViewer.frame = ({ azimuth, pitch, zoom, targetY }) => {
      orbit.command('reset');
      Object.assign(orbit.view, { azimuth, pitch, zoom });
      center.set(0, targetY, 0);
      invalidate();
    };
  }
  const observer = new ResizeObserver(invalidate);
  observer.observe(mount);
  document.addEventListener('visibilitychange', invalidate);
  window.addEventListener('pageshow', invalidate);
  canvas.addEventListener('webglcontextlost', fail);
  renderer.debug.onShaderError = (gl, program, vertex, fragment) => {
    console.error('Mannequin 3D', gl.getProgramInfoLog(program), gl.getShaderInfoLog(vertex), gl.getShaderInfoLog(fragment));
    rasterWarning = true;
  };

  handle = {
    configure() {
      orbit.configure(config);
      const light = config.theme === 'light';
      hemisphere.intensity = light ? 1.31 : 1.50;
      floor.theme(light);
      surface?.recolor(config);
      if (config.paused && frame) {
        cancelAnimationFrame(frame);
        frame = 0;
      }
      invalidate();
    },
    command: orbit.command,
    metrics() {
      return {
        frames, view: { ...orbit.view }, loadMs, firstFrameMs, renderTimes: [...renderTimes], frameTimes: [...frameTimes],
        drawCalls: renderer.info.render.calls, triangles: renderer.info.render.triangles,
        contextLost: renderer.getContext().isContextLost(), size: [canvas.width, canvas.height],
      };
    },
    dispose() {
      if (frame) cancelAnimationFrame(frame);
      clearTimeout(detailTimer);
      observer.disconnect();
      document.removeEventListener('visibilitychange', invalidate);
      window.removeEventListener('pageshow', invalidate);
      canvas.removeEventListener('webglcontextlost', fail);
      orbit.dispose();
      surface?.dispose();
      floor.dispose();
      renderer.dispose();
      renderer.forceContextLoss();
      canvas.remove();
    },
  };
  const beforeLoad = performance.now();
  const loaded = await loadSurface();
  if (disposed) {
    loaded.dispose();
    return;
  }
  surface = loaded;
  loadMs = performance.now() - beforeLoad;
  const bounds = new Box3().setFromObject(surface.model);
  center.y = bounds.max.y * 0.50;
  scene.add(surface.model);
  handle.configure();
}

start().catch((error) => {
  if (!disposed) console.error('Mannequin 3D', error);
  fail();
});
