import { forwardRef, useEffect, useImperativeHandle, useRef, useState } from 'react';
import viewerVersion from './generated/viewerVersion';
import viewerFemaleVersion from './generated/viewerFemaleVersion';
import { BODY_MAP_CHANNEL } from './messages';

const frameStyle = { position: 'absolute', inset: 0, width: '100%', height: '100%', border: 0 };
const baseUrl = (process.env.EXPO_PUBLIC_WEB_BASE_URL ?? '').trim().replace(/\/+$/, '');
const sources = {
  male: `${baseUrl}/body-map/viewer.html?v=${viewerVersion}`,
  female: `${baseUrl}/body-map/viewer-female.html?v=${viewerFemaleVersion}`,
};

const ViewerHost = forwardRef(function ViewerHost({ character, onEvent }, ref) {
  const frame = useRef(null);
  const [canLoad, setCanLoad] = useState(false);
  useImperativeHandle(ref, () => ({
    send(message) {
      frame.current?.contentWindow?.postMessage({ channel: BODY_MAP_CHANNEL, ...message }, '*');
    },
  }), []);

  useEffect(() => {
    const element = frame.current;
    const child = element.contentWindow;
    function receive(event) {
      if (event.source === child && event.data?.channel === BODY_MAP_CHANNEL) onEvent(event.data);
    }
    window.addEventListener('message', receive);
    function load() {
      onEvent({ type: 'loading' });
      setCanLoad(true);
    }
    let observer;
    if (typeof IntersectionObserver === 'undefined') {
      load();
    } else {
      observer = new IntersectionObserver(([entry]) => {
        if (!entry.isIntersecting) return;
        observer.disconnect();
        load();
      }, { rootMargin: '160px' });
      observer.observe(element);
    }
    return () => {
      observer?.disconnect();
      window.removeEventListener('message', receive);
      if (!element.isConnected) child?.postMessage({ channel: BODY_MAP_CHANNEL, type: 'dispose' }, '*');
    };
  }, [onEvent]);

  return <iframe ref={frame} title="Mannequin 3D interactif" sandbox="allow-scripts"
    src={canLoad ? sources[character] : undefined} tabIndex={canLoad ? undefined : -1} aria-hidden={!canLoad}
    onError={() => onEvent({ type: 'failure' })} style={frameStyle} />;
});

export default ViewerHost;
