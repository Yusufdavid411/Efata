export function createSupabaseVerifier({ url, key, findIdentity, fetcher = fetch }) {
  const endpoint = new URL('/auth/v1/user', url);
  return async (token) => {
    const response = await fetcher(endpoint, {
      headers: { apikey: key, Authorization: 'Bearer ' + token },
      signal: AbortSignal.timeout(5000),
      redirect: 'error',
    });
    if ([400, 401, 403].includes(response.status)) return null;
    if (!response.ok) throw new Error('EFATA identity service unavailable');
    const user = await response.json();
    if (user.is_anonymous === true || !user.email_confirmed_at ||
        typeof user.id !== 'string' ||
        !/^[\da-f]{8}-(?:[\da-f]{4}-){3}[\da-f]{12}$/i.test(user.id)) return null;
    if (!findIdentity) {
      if (typeof user.email !== 'string' || !user.email) return null;
      return { uid: user.id, email: user.email.trim().toLowerCase(),
        emailVerified: true, supabaseAuthId: user.id,
        registrationRole: user.user_metadata?.role };
    }
    const identity = await findIdentity(user.id);
    if (!identity) return null;
    const verifiedAuthEmail = typeof user.email === 'string' ? user.email.trim().toLowerCase() : '';
    return verifiedAuthEmail ? { ...identity, verifiedAuthEmail } : identity;
  };
}

export function createEmailChangeRequester({ url, key, fetcher = fetch }) {
  const endpoint = new URL('/auth/v1/user', url);
  return async (token, email) => {
    const response = await fetcher(endpoint, {
      method: 'PUT',
      headers: { apikey: key, Authorization: 'Bearer ' + token, 'Content-Type': 'application/json' },
      body: JSON.stringify({ email }),
      signal: AbortSignal.timeout(7000),
      redirect: 'error',
    });
    await response.body?.cancel();
    if (response.ok) return;
    const statusCode = response.status === 429 ? 429 : response.status === 401 ? 401 : response.status < 500 ? 400 : 503;
    throw Object.assign(new Error('email_change_failed'), { statusCode });
  };
}
