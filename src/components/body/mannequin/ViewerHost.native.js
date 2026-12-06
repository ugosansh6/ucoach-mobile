import { forwardRef, useEffect, useImperativeHandle, useRef } from 'react';
import { StyleSheet } from 'react-native';
import { WebView } from 'react-native-webview';
import html from './generated/viewerHtml';
import femaleHtml from './generated/viewerFemaleHtml';
import { BODY_MAP_CHANNEL } from './messages';

const sources = { male: { html }, female: { html: femaleHtml } };

const ViewerHost = forwardRef(function ViewerHost({ character, onEvent }, ref) {
  const webview = useRef(null);
  useImperativeHandle(ref, () => ({
    send({ type, state, action }) {
      const method = type === 'state' ? 'configure' : 'command';
      const argument = JSON.stringify(type === 'state' ? state : action);
      webview.current?.injectJavaScript(`window.BodyMapViewer?.${method}(${argument}); true;`);
    },
  }), []);
  useEffect(() => {
    const mountedView = webview.current;
    return () => mountedView?.injectJavaScript('window.BodyMapViewer?.dispose(); true;');
  }, []);

  function receive(event) {
    try {
      const message = JSON.parse(event.nativeEvent.data);
      if (message?.channel === BODY_MAP_CHANNEL) onEvent(message);
    } catch {
      // Ignore messages outside the viewer protocol.
    }
  }

  const fail = () => onEvent({ type: 'failure' });
  return <WebView ref={webview} source={sources[character]} containerStyle={StyleSheet.absoluteFill}
    style={styles.transparent} accessibilityLabel="Mannequin 3D interactif"
    originWhitelist={['*']} onShouldStartLoadWithRequest={(request) => request.url === 'about:blank'}
    scrollEnabled={false} bounces={false} overScrollMode="never" setSupportMultipleWindows={false}
    onMessage={receive} onError={fail} onContentProcessDidTerminate={fail} onRenderProcessGone={fail} />;
});

const styles = StyleSheet.create({ transparent: { backgroundColor: 'transparent' } });
export default ViewerHost;
