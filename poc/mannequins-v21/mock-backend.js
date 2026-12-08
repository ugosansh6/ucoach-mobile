(() => {
  const user = {
    id: '00000000-0000-0000-0000-000000120700', aud: 'authenticated', role: 'authenticated',
    email: 'preview@example.invalid', app_metadata: {}, user_metadata: {}, created_at: '2026-12-01T10:00:00Z',
  };
  const expires = Math.floor(Date.now() / 1000) + 3600;
  const encode = value => btoa(JSON.stringify(value)).replace(/=/g, '').replace(/\+/g, '-').replace(/\//g, '_');
  const accessToken = encode({ alg: 'HS256', typ: 'JWT' }) + '.' + encode({ sub: user.id, exp: expires }) + '.fixture';
  localStorage.setItem('sb-ugerod-tests-auth-token', JSON.stringify({
    access_token: accessToken, refresh_token: 'fixture', token_type: 'bearer', user,
    expires_at: expires, expires_in: 3600,
  }));
  const fixtures = new Map(ugerodFixtures.map(row => [row.id, row]));
  const fetchAsset = window.fetch.bind(window);
  window.fetch = (input, config) => {
    const url = new URL(input instanceof Request ? input.url : input, location.href);
    if (url.hostname !== 'ugerod-tests.invalid') return fetchAsset(input, config);
    const method = config?.method ?? (input instanceof Request ? input.method : 'GET');
    let rows = [];
    if (method === 'POST' && url.pathname === '/rest/v1/rpc/catalogue_exercise_muscles_v22') {
      const { p_exercise_id } = JSON.parse(config.body);
      const sample = fixtures.get(p_exercise_id);
      rows = ['primary', 'secondary'].flatMap(priority => (sample?.[priority] ?? []).map(muscle_id => ({ muscle_id, priority })));
      return Promise.resolve(new Response(JSON.stringify(rows), { headers: { 'Content-Type': 'application/json' } }));
    }
    if (method === 'GET' && url.pathname === '/auth/v1/user') rows = user;
    if (method === 'GET' && url.pathname === '/rest/v1/exercise_muscles') {
      const sample = fixtures.get(url.searchParams.get('exercise_id')?.slice(3));
      rows = ['primary', 'secondary'].flatMap(priority => (sample?.[priority] ?? []).map(muscle_id => ({ muscle_id, priority })));
    }
    return Promise.resolve(new Response(JSON.stringify(rows), {
      status: method === 'GET' ? 200 : 405, headers: { 'Content-Type': 'application/json' },
    }));
  };
})();
