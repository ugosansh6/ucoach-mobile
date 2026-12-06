const TAP_SLOP = 8;
const TURN = 0.010;
const MIN_PITCH = -0.22;
const MAX_PITCH = 0.42;
const MIN_ZOOM = 0.88;
const MAX_ZOOM = 2.35;
const TAU = Math.PI * 2;

const clamp = (value, min, max) => Math.min(max, Math.max(min, value));
const separation = (a, b) => Math.hypot(a.x - b.x, a.y - b.y);

export function createOrbit(canvas, { invalidate, onTap }) {
  const view = { azimuth: 0.30, pitch: 0.09, zoom: 1 };
  const pointers = new Map();
  let tap = null;
  let pinch = 0;
  let velocity = 0;
  let lastTurn = 0;
  let lastFrame = 0;
  let config = { rotation: true, zoom: true, paused: false };

  function turn(dx, dy) {
    view.azimuth = (view.azimuth - dx * TURN) % TAU;
    view.pitch = clamp(view.pitch + dy * TURN * 0.5, MIN_PITCH, MAX_PITCH);
    invalidate();
  }

  function zoomBy(factor) {
    if (!config.zoom || config.paused) return;
    view.zoom = clamp(view.zoom * factor, MIN_ZOOM, MAX_ZOOM);
    invalidate();
  }

  function pointerDown(event) {
    if (config.paused || event.button !== 0) return;
    const point = { x: event.clientX, y: event.clientY };
    canvas.setPointerCapture(event.pointerId);
    velocity = 0;
    lastTurn = 0;
    tap = pointers.size === 0 ? point : null;
    pointers.set(event.pointerId, point);
    if (pointers.size === 2) pinch = separation(...pointers.values());
  }

  function pointerMove(event) {
    const previous = pointers.get(event.pointerId);
    if (!previous) return;
    const point = { x: event.clientX, y: event.clientY };
    pointers.set(event.pointerId, point);
    if (pointers.size === 2) {
      const distance = separation(...pointers.values());
      if (pinch > 0) zoomBy(distance / pinch);
      pinch = distance;
    } else if (pointers.size === 1) {
      if (tap && separation(tap, point) <= TAP_SLOP) return;
      const start = tap ?? previous;
      tap = null;
      if (!config.rotation) return;
      const dx = point.x - start.x;
      const time = performance.now();
      velocity = clamp(dx / Math.max(12, time - lastTurn), -0.85, 0.85);
      lastTurn = time;
      turn(dx, point.y - start.y);
    }
  }

  function endPointer(event) {
    if (!pointers.has(event.pointerId)) return;
    const point = { x: event.clientX, y: event.clientY };
    const pressed = event.type === 'pointerup' && tap && separation(tap, point) <= TAP_SLOP;
    tap = null;
    pointers.delete(event.pointerId);
    pinch = pointers.size === 2 ? separation(...pointers.values()) : 0;
    if (pressed) onTap(point.x, point.y);
    if (event.type !== 'pointerup' || performance.now() - lastTurn > 72) velocity = 0;
    lastFrame = 0;
    if (!pointers.size && velocity !== 0) invalidate();
  }

  function wheel(event) {
    if (!config.zoom || config.paused) return;
    event.preventDefault();
    const units = event.deltaMode === 1 ? 16 : event.deltaMode === 2 ? canvas.clientHeight : 1;
    zoomBy(Math.exp(clamp(-event.deltaY * units * 0.0015, -0.32, 0.32)));
  }

  function command(action) {
    if (action === 'reset') {
      cancel();
      Object.assign(view, { azimuth: 0.30, pitch: 0.09, zoom: 1 });
      invalidate();
    } else if (action === 'zoomIn') zoomBy(1.20);
    else if (action === 'zoomOut') zoomBy(1 / 1.20);
  }

  function keyDown(event) {
    if (config.paused || event.altKey || event.ctrlKey || event.metaKey) return;
    const steps = { ArrowLeft: [24, 0], ArrowRight: [-24, 0], ArrowUp: [0, 15], ArrowDown: [0, -15] };
    const actions = { '+': 'zoomIn', '=': 'zoomIn', '-': 'zoomOut', '0': 'reset' };
    if (steps[event.key] && config.rotation) turn(...steps[event.key]);
    else if (actions[event.key]) command(actions[event.key]);
    else return;
    event.preventDefault();
  }

  const listeners = {
    pointerdown: pointerDown, pointermove: pointerMove, pointerup: endPointer,
    pointercancel: endPointer, lostpointercapture: endPointer, wheel, keydown: keyDown,
  };
  for (const [type, handler] of Object.entries(listeners)) {
    canvas.addEventListener(type, handler, type === 'wheel' ? { passive: false } : undefined);
  }

  function cancel() {
    const ids = [...pointers.keys()];
    pointers.clear();
    for (const id of ids) {
      if (canvas.hasPointerCapture(id)) canvas.releasePointerCapture(id);
    }
    tap = null;
    pinch = 0;
    velocity = 0;
  }

  return {
    view,
    command,
    configure(next) {
      if (next.paused && !config.paused) cancel();
      if (!next.rotation) velocity = 0;
      config = next;
      canvas.style.touchAction = config.rotation || config.zoom ? 'none' : 'manipulation';
    },
    settle(time) {
      if (pointers.size || Math.abs(velocity) < 0.018) return false;
      const elapsed = lastFrame ? clamp(time - lastFrame, 1, 32) : 16;
      lastFrame = time;
      view.azimuth = (view.azimuth - velocity * elapsed * TURN) % TAU;
      velocity *= Math.exp(-elapsed / 43);
      return Math.abs(velocity) >= 0.018;
    },
    dispose() {
      cancel();
      for (const [type, handler] of Object.entries(listeners)) canvas.removeEventListener(type, handler);
    },
  };
}
