import test from 'node:test';
import assert from 'node:assert/strict';
import { Readable } from 'node:stream';
import { createConfirmEmailHandler } from '../lib/confirm-email.mjs';

test('confirmation only consumes the token on POST and never returns a session', async () => {
  const token = 'a'.repeat(64);
  let calls = 0;
  const handler = createConfirmEmailHandler({
    url: 'https://example.test', key: 'test',
    fetcher: async (url, request) => {
      calls++;
      assert.equal(url.pathname, '/auth/v1/verify');
      assert.deepEqual(JSON.parse(request.body), { type: 'email', token_hash: token });
      return new Response(JSON.stringify({ access_token: 'not-for-browser' }));
    },
  });
  const run = async (method, url, content) => {
    const req = Object.assign(Readable.from(content ? [content] : []), { method, url });
    const res = { statusCode: 200, setHeader() {}, end(html) { this.html = html; } };
    await handler(req, res);
    return res;
  };
  const preview = await run('GET', '/confirm-email?token_hash=' + token);
  assert.match(preview.html, /<form/);
  assert.equal(calls, 0);
  const confirmed = await run('POST', '/confirm-email', 'token_hash=' + token);
  assert.match(confirmed.html, /Email confirmed/);
  assert.doesNotMatch(confirmed.html, /not-for-browser/);
  assert.equal(calls, 1);
});

test('email-change page waits for a click and distinguishes partial and final confirmation', async () => {
  const token = 'b'.repeat(64);
  let calls = 0;
  const handler = createConfirmEmailHandler({
    url: 'https://example.test', key: 'test',
    fetcher: async (_, request) => {
      assert.deepEqual(JSON.parse(request.body), { type: 'email_change', token_hash: token });
      calls++;
      return calls === 1
        ? Response.json({ msg: 'Confirmation link accepted. Please proceed to confirm link sent to the other email', code: '200' })
        : Response.json({ user: { email: 'new@example.test' }, access_token: 'not-for-browser' });
    },
  });
  const run = async (method, url, body) => {
    const req = Object.assign(Readable.from(body ? [body] : []), { method, url });
    const res = { statusCode: 200, setHeader() {}, end(html) { this.html = html; } };
    await handler(req, res);
    return res;
  };
  const preview = await run('GET', '/confirm-email?flow=email_change&token_hash=' + token);
  assert.match(preview.html, /Confirm your email change/);
  assert.match(preview.html, /name="flow" value="email_change"/);
  assert.equal(calls, 0);
  const query = 'flow=email_change&token_hash=' + token;
  const partial = await run('POST', '/confirm-email', query);
  assert.match(partial.html, /Check your other inbox/);
  assert.doesNotMatch(partial.html, /Email address updated/);
  const final = await run('POST', '/confirm-email', query);
  assert.match(final.html, /Email address updated/);
  assert.doesNotMatch(final.html, /new@example.test|not-for-browser/);
  const unexpected = await run('POST', '/confirm-email', 'flow=other&token_hash=' + token);
  assert.equal(unexpected.statusCode, 400);
  assert.equal(calls, 2);
});
