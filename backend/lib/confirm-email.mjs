export function createConfirmEmailHandler({ url, key, fetcher = fetch } = {}) {
  return async function confirmEmail(req, res) {
    res.setHeader('Content-Type', 'text/html; charset=utf-8');
    res.setHeader('Cache-Control', 'no-store');
    res.setHeader('Referrer-Policy', 'no-referrer');
    res.setHeader('Content-Security-Policy', "default-src 'none'; style-src 'unsafe-inline'; form-action 'self'; frame-ancestors 'none'; base-uri 'none'");
    const query = new URL(req.url, 'https://api.efata.io').searchParams;
    // Keep the token out of the POST URL and do not consume it on email scanner GETs.
    let token = query.get('token_hash') ?? '';
    let flow = query.get('flow') ?? 'signup';
    if (req.method === 'POST') {
      if (req.body && typeof req.body === 'object' && !Buffer.isBuffer(req.body)) {
        token = typeof req.body.token_hash === 'string' ? req.body.token_hash : '';
        flow = req.body.flow ?? 'signup';
      } else {
        let body = req.body?.toString() ?? '';
        if (req.body == null) {
          for await (const chunk of req) {
            body += chunk;
            if (body.length > 1024) { res.statusCode = 413; return res.end(); }
          }
        }
        if (body.length > 1024) { res.statusCode = 413; return res.end(); }
        const form = new URLSearchParams(body);
        token = form.get('token_hash') ?? '';
        flow = form.get('flow') ?? 'signup';
      }
    }
    const changing = flow === 'email_change';
    const valid = (flow === 'signup' || changing) && /^[A-Za-z0-9_-]{32,256}$/.test(token);
    let title = changing ? 'Confirm your email change' : 'Confirm your email';
    let message = changing
      ? 'Confirm this request to change the email address on your Efata account.'
      : 'Confirm this address to finish setting up your Efata account.';
    let action = valid && req.method === 'GET'
      ? `<form method="post" action="/confirm-email"><input type="hidden" name="token_hash" value="${token}"><input type="hidden" name="flow" value="${changing ? 'email_change' : 'signup'}"><button>Confirm email</button></form>`
      : '';
    if (req.method === 'POST' && valid && url && key) {
      try {
        const result = await fetcher(new URL('/auth/v1/verify', url), {
          method: 'POST', redirect: 'error', signal: AbortSignal.timeout(7000),
          headers: { apikey: key, 'Content-Type': 'application/json' },
          body: JSON.stringify({ type: changing ? 'email_change' : 'email', token_hash: token }),
        });
        if (result.ok && changing) {
          const response = await result.json();
          if (response?.msg === 'Confirmation link accepted. Please proceed to confirm link sent to the other email') {
            title = 'One more step';
            message = 'This address is confirmed. Check your other inbox and confirm there, too. Your Efata email won’t change until both steps are done.';
            action = '<a href="efata://login">Open Efata</a>';
          } else if (response?.user?.email && response?.access_token) {
            title = 'Email address updated';
            message = 'Return to Efata and reopen Profile Info. If asked to sign in again, use your new email address.';
            action = '<a href="efata://login">Open Efata</a>';
          } else res.statusCode = 503;
        } else {
          await result.body?.cancel();
          if (result.ok) {
            title = 'Email confirmed';
            message = 'Your Efata account is ready. Open the app and sign in with your email and password.';
            action = '<a href="efata://login">Open Efata</a>';
          } else if (result.status >= 500 || result.status === 429) res.statusCode = 503;
        }
      } catch { res.statusCode = 503; }
    } else if (req.method === 'POST' && valid) res.statusCode = 503;
    if (!action) {
      if (res.statusCode === 503) {
        title = 'Confirmation temporarily unavailable';
        message = 'Try the link from your email again shortly.';
      } else {
        res.statusCode = ['GET', 'POST'].includes(req.method) ? 400 : 405;
        title = 'Confirmation link unavailable';
        message = changing
          ? 'This link is invalid, expired, or already used. If Profile Info still shows your old address, request a new change in the app.'
          : 'This link is invalid, expired, or already used. If you already confirmed your email, sign in from the app.';
      }
      action = '<a href="efata://login">Open EFATA</a>';
    }
    return res.end(`<!doctype html><html lang="en"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>${title} | EFATA</title><style>body{font:16px system-ui,sans-serif;color:#142520;margin:0;background:#f1f8f6;padding:24px}main{max-width:30rem;margin:10vh auto;padding:clamp(24px,6vw,44px);background:white;border:1px solid #d8e8e3;border-radius:24px}strong{color:#08665d;letter-spacing:.12em}h1{font-size:clamp(1.65rem,6vw,2.2rem);line-height:1.15;margin:16px 0}p{line-height:1.55;margin-bottom:24px}a,button{display:inline-block;background:#08665d;color:white;border:0;border-radius:8px;padding:12px 18px;text-decoration:none;font:inherit;cursor:pointer}</style><main><strong>EFATA</strong><h1>${title}</h1><p>${message}</p>${action}</main></html>`);
  };
}

export default createConfirmEmailHandler({
  url: process.env.EFATA_SUPABASE_URL,
  key: process.env.EFATA_SUPABASE_PUBLIC_KEY,
});
