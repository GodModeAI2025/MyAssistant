import test from 'node:test';
import assert from 'node:assert/strict';
import { EventEmitter } from 'node:events';
import { Readable } from 'node:stream';
import { mkdtempSync, rmSync, readFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { randomBytes } from 'node:crypto';
import { configuration, handler } from './relay.mjs';

// No real accounts, requests, servers, or access to the caller's environment.
const env = {
  LUMI_SERVICE_TOKEN: randomBytes(32).toString('base64url'),
  ANTHROPIC_API_KEY: randomBytes(32).toString('base64url'),
  ANTHROPIC_MODEL: 'local-stub'
};
const chat = { text: 'Und Italien? ', history: [
  { user: true, text: 'Hauptstadt von Frankreich?' },
  { user: false, text: 'Paris' }
] };
const authorization = 'Bearer ' + env.LUMI_SERVICE_TOKEN;
const liveEnv = {
  LUMI_MODE: 'live',
  LUMI_LIVE_TOKEN: randomBytes(32).toString('base64url'),
  OPENAI_API_KEY: randomBytes(32).toString('base64url')
};
const openLive = {
  url: '/v1/live', body: {}, headers: {authorization: 'Bearer ' + liveEnv.LUMI_LIVE_TOKEN}
};

test('Live authorizes a separate device token, requires a server key and rejects mixed credentials', () => {
  for (const override of [{LUMI_MODE:'other'}, {LUMI_LIVE_TOKEN:''}, {OPENAI_API_KEY:''},
    {LUMI_LIVE_TOKEN:liveEnv.OPENAI_API_KEY}, {LUMI_SERVICE_TOKEN:liveEnv.LUMI_LIVE_TOKEN},
    {LUMI_LIVE_TOKEN:'sk-' + randomBytes(32).toString('hex')},
    {LUMI_LIVE_TOKEN:'ek_' + randomBytes(32).toString('hex')}]) {
    assert.throws(() => configuration({ ...liveEnv, ...override }));
  }
  assert.equal(configuration(liveEnv).port,8788);
});

test('Only authenticated, empty, live-only requests can issue an access credential', async () => {
  let calls = 0;
  const live = handler(configuration(liveEnv), async () => { calls++; });
  const chatOnly = handler(configuration(env), async () => { calls++; });
  for (const [options, status] of [
    [{url:'/v1/chat'},404], [{method:'GET'},405], [{headers:{authorization}},401],
    [{body:{model:'custom'}},400], [{body:{name:'hello'}},400],
    [{body:[]},400], [{raw:' '.repeat(33)},413]
  ]) {
    assert.equal((await invoke(live, {...openLive,...options}).done).status,status);
  }
  assert.equal((await invoke(chatOnly, openLive).done).status,404);
  assert.equal(calls,0);
});

test('Live returns only a short-lived access value, never the upstream response or long-lived token', async () => {
  const value = 'ek_' + randomBytes(32).toString('base64url');
  let request;
  const handle = handler(configuration({...liveEnv,LUMI_DAILY_LIMIT:1}), async (url, options) => {
    request = {url,options};
    return Response.json({value, session:{secrets:'not returned'}});
  });
  const res = await invoke(handle, openLive).done;
  assert.equal(res.status,200);
  assert.deepEqual(res.body,{value});
  assert.equal(res.headers['Cache-Control'],'no-store');
  assert.equal(request.url,'https://api.openai.com/v1/realtime/client_secrets');
  assert.equal(request.options.redirect,'error');
  assert.equal(request.options.headers.authorization,'Bearer ' + liveEnv.OPENAI_API_KEY);
  assert.match(request.options.headers['OpenAI-Safety-Identifier'],/^[0-9a-f]{64}$/);
  assert.deepEqual(JSON.parse(request.options.body),{
    expires_after:{anchor:'created_at',seconds:60},session:{type:'realtime',model:'gpt-realtime-2.1'}
  });
  assert.ok(!JSON.stringify(request.options).includes(liveEnv.LUMI_LIVE_TOKEN));
  assert.equal((await invoke(handle, openLive).done).status,429);
});

test('Malformed or failed Live replies do not disclose the provider response', async () => {
  for (const upstream of [
    Response.json({value:liveEnv.OPENAI_API_KEY}),
    Response.json({value:'ek_invalid\\nheader'}),
    Response.json({value:'ek_invalid\nheader'}),
    new Response('private failure',{status:401})
  ]) {
    const handle = handler(configuration(liveEnv), async () => upstream);
    const res = await invoke(handle, openLive).done;
    assert.equal(res.status,502);
    assert.deepEqual(Object.keys(res.body),['error']);
  }
});

function invoke(handle, overrides = {}) {
  const request = Object.assign(Readable.from([Buffer.from(overrides.raw ?? JSON.stringify(overrides.body ?? chat))]), {
    url: overrides.url ?? '/v1/chat',
    method: overrides.method ?? 'POST',
    headers: { authorization, 'content-type': 'application/json', ...overrides.headers },
    headersDistinct: { authorization: [authorization] }, complete: true
  });
  const reply = Object.assign(new EventEmitter(), {
    writeHead(status, headers) { Object.assign(this, { status, headers, headersSent: true }); },
    end(payload) { this.body = JSON.parse(payload); }
  });
  return { reply, done: handle(request, reply).then(() => reply) };
}

test('Configuration rejects unsafe origins and missing values', () => {
  for (const override of [{LUMI_SERVICE_TOKEN: ''}, {ANTHROPIC_API_KEY: ''},
    {LUMI_SERVICE_TOKEN: env.ANTHROPIC_API_KEY}, {LUMI_HOST: '0.0.0.0'}, {LUMI_DAILY_LIMIT: 0}]) {
    assert.throws(() => configuration({ ...env, ...override }));
  }
  assert.equal(configuration(env).host, '127.0.0.1');
});

test('Rejects malformed data before the provider is called', async () => {
  let calls = 0;
  const handle = handler(configuration(env), async () => { calls++; });
  for (const [options, expected] of [
    [{ url: '/wrong' },404], [{ method: 'GET' },405], [{ headers:{ authorization:'' } },401],
    [{ headers:{ 'content-type':'text/plain' } },415], [{ raw:'!' },400],
    [{ raw:' '.repeat(65537) },413], [{ body:{ ...chat, unexpected:true } },400],
    [{ body:{ ...chat, text:'  ' } },400], [{ body:{ ...chat, history:Array(9).fill(chat.history[0]) } },400]
  ]) {
    const reply = await invoke(handle, options).done;
    assert.equal(reply.status, expected);
    assert.equal(reply.headers['Cache-Control'], 'no-store');
  }
  assert.equal(calls, 0);
});

test('Sends only text and conversation roles and returns just visible text', async () => {
  let args;
  const handle = handler(configuration(env), async (url, options) => {
    args = options;
    return Response.json({ content:[{type:'text', text:' Rom '},{type:'other', text:'ignored'}] });
  });
  const response = await invoke(handle).done;
  assert.equal(response.status, 200);
  assert.deepEqual(response.body, { text:'Rom' });
  assert.equal(args.redirect, 'error');
  assert.equal(args.headers.authorization, undefined);
  assert.deepEqual(JSON.parse(args.body).messages, [
    {role:'user', content:'Hauptstadt von Frankreich?'}, {role:'assistant', content:'Paris'},
    {role:'user',content:'Und Italien?'}
  ]);
});

test('Quota survives a restart and counts failed upstream calls', async t => {
  const dir = mkdtempSync(join(tmpdir(), 'lumi-quota-'));
  t.after(() => rmSync(dir, {recursive:true, force:true}));
  const config = configuration({...env, LUMI_DAILY_LIMIT:1, LUMI_QUOTA_FILE:join(dir,'state')});
  let calls = 0;
  const transport = async () => { calls++; return new Response('private failure', {status:529}); };
  const failed = await invoke(handler(config, transport)).done;
  assert.equal(failed.status,503);
  assert.deepEqual(failed.body, {error:'provider_busy'});
  assert.equal(JSON.parse(readFileSync(config.quotaFile)).used, 1);
  const retry = await invoke(handler(config, transport)).done;
  assert.equal(retry.status,429);
  assert.ok(retry.headers['Retry-After'] > 0);
  assert.equal(calls,1);
});

test('A disconnect cancels the running provider call and suppresses late replies', async () => {
  const started = Promise.withResolvers();
  const handle = handler(configuration(env), async (_, {signal}) => {
    started.resolve(signal);
    return new Promise((_,reject) => signal.addEventListener('abort',()=>reject(signal.reason), {once:true}));
  });
  const {reply,done} = invoke(handle);
  const signal = await started.promise;
  reply.emit('close');
  await done;
  assert.ok(signal.aborted);
  assert.equal(reply.headersSent, undefined);
});

test('Limits simultaneous requests and resumes when a slot is free', async () => {
  const started = Promise.withResolvers();
  const release = Promise.withResolvers();
  let active=0;
  const handle = handler(configuration(env), async () => {
    if (++active === 3) started.resolve();
    await release.promise;
    return Response.json({ content:[{type:'text', text:'OK'}] });
  });
  const first = Array.from({length:3}, () => invoke(handle).done);
  await started.promise;
  const overflow = await invoke(handle).done;
  assert.equal(overflow.status,429);
  assert.deepEqual(overflow.body,{error:'busy'});
  release.resolve();
  for (const reply of await Promise.all(first)) assert.equal(reply.status,200);
  assert.equal((await invoke(handle).done).status,200);
});
